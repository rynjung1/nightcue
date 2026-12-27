import Foundation
import NightcueCore
import Synchronization

/// Everything that sounds at night: the noise, and one cue at a time that is never louder than the ceiling.
///
/// `render` belongs to one thread, the audio thread: it doesn't allocate, free memory, lock, or call anything that may
/// wait. It reads the ceiling itself, right before the gain, so no order of the other calls lets out a louder sample.
/// Those may come from any thread.
///
/// How a cue gets there: `play` puts it into `next`, and whoever swaps it out of there has it, the audio thread or a
/// later call. `held` keeps every cue in memory until the audio thread has said, with `done`, that it is through with
/// it. So the memory is always freed by a later call, or together with this object.
///
/// Only for one run of the engine. After a halt it isn't used again: a cue that was cut off there would go on when
/// `render` is called again. The next run gets a new one, with the ceiling of this one.
///
/// `@unchecked Sendable`: the variables are used by `render` alone.
final class NightSound: @unchecked Sendable {
    /// One cue that was accepted. Either it begins or it is cancelled, whichever comes first, and never both.
    final class Cue: Sendable {
        private enum Fate {
            static let open = 0
            static let begun = 1
            static let cancelled = 2
        }
        /// Its turn. Each cue has a higher one than all before it.
        let number: Int
        fileprivate let renderer: SoundRenderer
        private let fate = Atomic(Fate.open)

        fileprivate init(number: Int, renderer: SoundRenderer) {
            self.number = number
            self.renderer = renderer
        }

        var hasBegun: Bool { fate.load(ordering: .acquiring) == Fate.begun }
        var isCancelled: Bool { fate.load(ordering: .acquiring) == Fate.cancelled }

        /// It will never be heard, unless it has begun already. Then this does nothing and returns false.
        @discardableResult func cancel() -> Bool {
            let old = fate.compareExchange(
                expected: Fate.open, desired: Fate.cancelled, ordering: .acquiringAndReleasing)
            return old.exchanged || old.original == Fate.cancelled
        }

        fileprivate func stop() {
            cancel()
            renderer.stop()
        }

        /// Audio thread. Returns false if it was cancelled before.
        fileprivate func begin() -> Bool {
            let old = fate.compareExchange(
                expected: Fate.open, desired: Fate.begun, ordering: .acquiringAndReleasing)
            return old.exchanged || old.original == Fate.begun
        }
    }
    private struct Control {
        var ceiling: Ceiling
        /// The latest turn that was taken, and the latest one that may no longer sound, because it was used or stopped.
        var turns = 0
        var overTurns = 0
        var held: [Cue] = []
    }

    private let sampleRate: Double
    private let noise: SoundRenderer?
    /// Never locked by the audio thread.
    private let control: Mutex<Control>
    /// The bits of the ceiling's gain. Written only under `control`, so it only falls.
    private let highestGain: Atomic<UInt32>
    /// A cue that the audio thread hasn't taken yet.
    private let next = Atomic<Unmanaged<Cue>?>(nil)
    /// The audio thread never touches the cues up to this number again.
    private let done = Atomic(0)
    private let cueSounds = Atomic(false)
    /// 0 before the first.
    private let started = Atomic(0)

    /// The cue that sounds, and its number.
    private var present: (cue: Unmanaged<Cue>, number: Int)?
    private var isNoiseCutOff = false
    /// Room for 10 ms of a cue.
    private let room: UnsafeMutableBufferPointer<Float>

    /// `noise` as it is to sound, but turned down if it is above -30 dBFS; nil for a night without noise. Throws
    /// `.invalidLevel` for a bad ceiling. Takes a moment, so make it before it is needed.
    init(noise: [Float]?, sampleRate: Double, ceiling: DBFS) throws {
        let ceiling = try Ceiling(ceiling)
        self.noise = try noise.map {
            try SoundRenderer(
                samples: PinkNoise.limited($0, sampleRate: sampleRate), sampleRate: sampleRate,
                level: DBFS(value: 0), loops: true)
        }
        self.sampleRate = sampleRate
        control = Mutex(Control(ceiling: ceiling))
        highestGain = Atomic(Levels.gain(of: ceiling.level).bitPattern)
        let isUsable = SoundRenderer.isUsable(sampleRate)
        room = .allocate(capacity: isUsable ? Int(SoundRenderer.fade * sampleRate) : 480)
        room.initialize(repeating: 0)
    }

    deinit { room.deallocate() }

    /// For a `play` that follows. Take it when the cue is asked for: from then on a stop or a newer turn ends it, however
    /// long its sound takes to make. Doesn't touch a cue that sounds. One that `play` has accepted, but that hasn't begun,
    /// still sounds until the newer `play` replaces it.
    func newTurn() -> Int {
        control.withLock { control in
            control.turns += 1
            return control.turns
        }
    }

    /// Plays it once, for at most 5 s. Replaces a cue that sounds: that one fades out first. Returns the cue's number,
    /// which is its turn, or nil if there was a stop or a newer turn since, or the turn was used already. Then it changes
    /// nothing. Without a `turn` it takes one now. Throws `.invalidLevel` for a bad level, and then changes nothing.
    @discardableResult func play(_ samples: [Float], level: DBFS, turn: Int? = nil) throws -> Int? {
        // A bad level takes no turn, which would end a cue that is on its way.
        let level = try Levels.checked(level)
        let turn = turn ?? newTurn()
        return start(try renderer(of: samples, level: level), turn: turn)?.number
    }

    /// The first half of `play`. It copies the sound, so it doesn't belong into a lock.
    func renderer(of samples: [Float], level: DBFS) throws -> SoundRenderer {
        try SoundRenderer(samples: samples, sampleRate: sampleRate, level: level, loops: false)
    }

    /// The second half, which is quick. Each renderer is good for one cue.
    func start(_ renderer: SoundRenderer, turn: Int) -> Cue? {
        control.withLock { control in
            guard turn == control.turns, turn > control.overTurns else { return nil }
            control.overTurns = turn
            stopHeld(&control)
            let cue = Cue(number: turn, renderer: renderer)
            control.held.append(cue)
            // Empty since `stopHeld`: only calls that have the lock put something in.
            next.store(Unmanaged.passUnretained(cue), ordering: .releasing)
            return cue
        }
    }

    var ceiling: DBFS { control.withLock { $0.ceiling.level } }

    /// Never raises it. Returns the new one. Holds from the next 10 ms on, also for a cue that sounds. Throws
    /// `.invalidCeilingReduction` for one that is negative, NaN or infinite, and then changes nothing.
    func lowerCeiling(byDecibels decibels: Double) throws -> DBFS {
        try control.withLock { control in
            let level = try control.ceiling.lower(byDecibels: decibels)
            highestGain.store(Levels.gain(of: level).bitPattern, ordering: .releasing)
            return level
        }
    }

    /// Ends every cue that was asked for so far, for good, also one that is on its way.
    func stopCues() {
        control.withLock { control in
            control.overTurns = control.turns
            stopHeld(&control)
        }
    }

    /// For the rest of this object's life.
    func stopNoise() { noise?.stop() }

    /// Stops all cues, and lets go of those that the audio thread has no more use for.
    private func stopHeld(_ control: inout Control) {
        for cue in control.held { cue.stop() }
        // One that is still in there will never get to the audio thread.
        let waiting = next.exchange(nil, ordering: .acquiringAndReleasing) != nil
        if waiting { control.held.removeLast() }
        let done = done.load(ordering: .acquiring)
        control.held.removeAll { $0.number <= done }
    }

    /// How many cues are in memory.
    var heldCues: Int { control.withLock { $0.held.count } }

    /// Whether the last piece had a cue in it that wasn't over, also a cue at -160 dBFS.
    var isCueSounding: Bool { cueSounds.load(ordering: .acquiring) }

    /// The number of the cue that has begun to sound last. A new cue counts only once the old one has faded out, and one
    /// that was stopped before, or that has no samples, never does.
    var latestStartedCue: Int? {
        let number = started.load(ordering: .acquiring)
        return number > 0 ? number : nil
    }

    // MARK: The audio thread

    /// Ends the noise and every cue for good without a fade, also a cue that hasn't begun. For after a time in which nothing
    /// was heard.
    func cutOff() {
        isNoiseCutOff = true
        if let (cue, number) = present {
            present = nil
            Self.cancel(cue)
            done.store(number, ordering: .releasing)
        }
        if let cue = next.exchange(nil, ordering: .acquiringAndReleasing) {
            let number = Self.number(of: cue)
            Self.cancel(cue)
            done.store(number, ordering: .releasing)
        }
    }

    /// Overwrites `output` with the next frames.
    func render(into output: UnsafeMutableBufferPointer<Float>) {
        var hasCue = false
        var start = 0
        // In parts of 10 ms, so that a new ceiling or a new cue never waits for the end of a long piece.
        while start < output.count {
            let end = min(start + room.count, output.count)
            if renderPart(UnsafeMutableBufferPointer(rebasing: output[start..<end])) {
                hasCue = true
            }
            start = end
        }
        cueSounds.store(hasCue, ordering: .releasing)
    }

    /// Returns whether a cue was in it.
    private func renderPart(_ output: UnsafeMutableBufferPointer<Float>) -> Bool {
        if let noise, !isNoiseCutOff {
            noise.render(into: output)
        } else {
            output.update(repeating: 0)
        }
        if present == nil, let cue = next.exchange(nil, ordering: .acquiringAndReleasing) {
            present = (cue, Self.number(of: cue))
        }
        guard let (cue, number) = present else { return false }
        let part = UnsafeMutableBufferPointer(rebasing: room[..<output.count])
        let limit = Float(bitPattern: highestGain.load(ordering: .acquiring))
        let (hadSound, isOver) = Self.render(cue, into: part, atMost: limit)
        for index in output.indices { output[index] = min(max(output[index] + part[index], -1), 1) }
        if hadSound { started.store(number, ordering: .releasing) }
        if isOver {
            present = nil
            // From here on another thread may free it.
            done.store(number, ordering: .releasing)
        }
        return hadSound
    }

    // Functions of their own, never inlined: every reference to the cue ends with them, before `done` is stored. One
    // that ended later could be the last and free the cue here.

    @inline(never) private static func number(of cue: Unmanaged<Cue>) -> Int {
        cue.takeUnretainedValue().number
    }

    @inline(never) private static func cancel(_ cue: Unmanaged<Cue>) {
        cue.takeUnretainedValue().cancel()
    }

    /// Whether the cue sounded in this part, and whether it is over now. One that was stopped before it began never does.
    @inline(never) private static func render(
        _ cue: Unmanaged<Cue>, into part: UnsafeMutableBufferPointer<Float>, atMost limit: Float
    ) -> (hadSound: Bool, isOver: Bool) {
        let cue = cue.takeUnretainedValue()
        guard !cue.renderer.isFinished, cue.begin() else {
            part.update(repeating: 0)
            return (false, true)
        }
        cue.renderer.render(into: part, atMost: limit)
        return (true, cue.renderer.isFinished)
    }
}
