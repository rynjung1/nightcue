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
/// `@unchecked Sendable`: the variables are used by `render` alone.
final class NightSound: @unchecked Sendable {
    private final class Cue: Sendable {
        /// Counts up with each `play`.
        let number: Int
        let renderer: SoundRenderer

        init(number: Int, renderer: SoundRenderer) {
            self.number = number
            self.renderer = renderer
        }
    }
    private struct Control {
        var ceiling: Ceiling
        var plays = 0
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

    /// The cue that sounds, and its number.
    private var present: (cue: Unmanaged<Cue>, number: Int)?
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

    /// Plays it once, for at most 5 s. Replaces a cue that sounds: that one fades out first. Throws `.invalidLevel` for
    /// a bad level, and then changes nothing.
    func play(_ samples: [Float], level: DBFS) throws {
        // Before the lock, because it copies the sound.
        let renderer = try SoundRenderer(
            samples: samples, sampleRate: sampleRate, level: level, loops: false)
        control.withLock { control in
            stopHeld(&control)
            control.plays += 1
            let cue = Cue(number: control.plays, renderer: renderer)
            control.held.append(cue)
            // Empty since `stopHeld`: only calls that have the lock put something in.
            next.store(Unmanaged.passUnretained(cue), ordering: .releasing)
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

    /// Ends every cue that was played so far, for good.
    func stopCues() { control.withLock { stopHeld(&$0) } }

    /// For the rest of this object's life.
    func stopNoise() { noise?.stop() }

    /// Stops all cues, and lets go of those that the audio thread has no more use for.
    private func stopHeld(_ control: inout Control) {
        for cue in control.held { cue.renderer.stop() }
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

    // MARK: The audio thread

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
        if let noise { noise.render(into: output) } else { output.update(repeating: 0) }
        if present == nil, let cue = next.exchange(nil, ordering: .acquiringAndReleasing) {
            present = (cue, Self.number(of: cue))
        }
        guard let (cue, number) = present else { return false }
        let part = UnsafeMutableBufferPointer(rebasing: room[..<output.count])
        let limit = Float(bitPattern: highestGain.load(ordering: .acquiring))
        let (hadSound, isOver) = Self.render(cue, into: part, atMost: limit)
        for index in output.indices { output[index] = min(max(output[index] + part[index], -1), 1) }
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

    /// Whether the cue wasn't over before, and whether it is now.
    @inline(never) private static func render(
        _ cue: Unmanaged<Cue>, into part: UnsafeMutableBufferPointer<Float>, atMost limit: Float
    ) -> (hadSound: Bool, isOver: Bool) {
        let renderer = cue.takeUnretainedValue().renderer
        let hadSound = !renderer.isFinished
        renderer.render(into: part, atMost: limit)
        return (hadSound, renderer.isFinished)
    }
}
