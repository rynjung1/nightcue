import Foundation
import NightcueCore
import Synchronization

/// How far a start goes.
enum Mode: String, Sendable, CaseIterable {
    case activation = "activation only"
    case silence = "activation with silence"
    case sound = "with the sound"
}

/// Starts and ends one run at a time, and records what the phone says meanwhile.
///
/// The sound is heard only while the outputs hold none of the phone's own. Whatever ends a run silences it
/// on its own thread, at once and for good. The hardware follows on `queue`.
final class Probe: Sendable {
    typealias Outputs = Set<AudioOutput>

    /// How long a start waits for headphones, and how long a silent run lasts, in seconds.
    static let patience = 15.0
    static let longest = 600.0
    static let samples = [0.5, 1, 3, 10]
    /// The same headphones must have been there for so long before the sound goes on: a switch to them may
    /// still halt the engine.
    static let steady = 0.5
    /// How often a silent run gets a new engine, and how long after a halt or a failure.
    static let restarts = 5
    static let restartDelay = 0.3
    /// How long the muted engine runs on after a change of outputs, so that its own notice is recorded.
    static let linger = 1.0

    #if DEBUG
    static let build = "Debug"
    #else
    static let build = "Release"
    #endif

    struct Ended: Error {}

    private struct Run {
        let id: Int
        let mode: Mode
        let level: DBFS
        let start: Double
        let voice: Voice
        /// Made for the sample rate of the present engine. Nil until it is ready.
        var renderer: SoundRenderer?
        /// The number of the present engine: how many have halted or failed while the run was silent.
        var engine = 0
        /// Whether that engine was started and hasn't halted. Before that a halt is an older engine's.
        var hasEngine = false
        /// When the next engine is due.
        var restartsAt: Double?
        /// The headphones that are there now, and since when.
        var seen: (outputs: Outputs, since: Double)?
        /// Where the sound is heard. Nil while it isn't.
        var outputs: Outputs?
        var isOver = false
        var fades = false
        /// When the muted engine is halted, if not at once.
        var lingersUntil: Double?
        var samplesTaken = 0

        /// Returns whether these headphones are new.
        mutating func see(_ outputs: Outputs, at time: Double) -> Bool {
            guard Probe.areHeadphones(outputs) else {
                seen = nil
                return false
            }
            guard seen?.outputs != outputs else { return false }
            seen = (outputs, time)
            return true
        }
    }

    private struct State {
        var run: Run?
        var count = 0
        /// Grows with every notice about outputs.
        var changes = 0
    }

    private let hardware: any AudioHardware
    private let now: @Sendable () -> Double
    private let makeSound: @Sendable (Double, DBFS) throws -> SoundRenderer
    /// The buffer and the sample rate that iOS granted.
    private let grants: @Sendable () -> String
    /// Seconds since the start, and what happened. Must return soon.
    private let record: @Sendable (Double, String) -> Void
    private let ticks: Bool
    private let queue = DispatchQueue(label: "s4.audio", qos: .userInitiated)
    /// Never held during a call to the hardware.
    private let state = Mutex(State())

    /// Touches no audio.
    init(
        hardware: any AudioHardware, now: @escaping @Sendable () -> Double,
        ticks: Bool = true,
        makeSound: @escaping @Sendable (Double, DBFS) throws -> SoundRenderer = Probe.signature,
        grants: @escaping @Sendable () -> String = { "" },
        record: @escaping @Sendable (Double, String) -> Void
    ) {
        self.hardware = hardware
        self.now = now
        self.ticks = ticks
        self.makeSound = makeSound
        self.grants = grants
        self.record = record
        hardware.observe { [weak self] in self?.handle($0) }
    }

    /// Always the same one.
    static func signature(sampleRate: Double, level: DBFS) throws -> SoundRenderer {
        let samples = SignatureCatalog.subjects.first.flatMap {
            SignatureCatalog.samples(for: $0, sampleRate: sampleRate)
        }
        guard let samples else { throw Ended() }
        return try SoundRenderer(
            samples: samples, sampleRate: sampleRate, level: level, loops: true)
    }

    // MARK: From outside

    /// In place of any run that goes on. Returns once the sound is ready, though maybe not yet heard.
    func start(_ mode: Mode, level: DBFS, from origin: String) async throws {
        let time = now()
        let voice = Voice(end: time + Self.longest, now: now)
        let id = state.withLock { state in
            state.run?.voice.mute()
            state.count += 1
            state.run = Run(
                id: state.count, mode: mode, level: level, start: time, voice: voice)
            return state.count
        }
        let loudness = mode == .sound ? ", \(Int(level.value)) dBFS" : ""
        record(0, "START \(mode.rawValue)\(loudness), from \(origin), \(Self.build) build")
        let rate = try await onQueue {
            // First, so that a run that is over by now has its samples too.
            if self.ticks { self.tickLater(id) }
            do { return try self.begin(id, mode, voice) } catch {
                // The first one isn't tried again.
                self.end(id, "didn't start")
                throw error
            }
        }
        guard mode == .sound else { return }
        try prepare(id, engine: 0, rate: rate, level: level)
        await settle()
    }

    /// Makes the sound for one engine, and opens it as soon as that is allowed. Not on the queue: it takes a
    /// while, and the silence plays meanwhile.
    private func prepare(_ id: Int, engine: Int, rate: Double, level: DBFS) throws {
        do {
            let renderer = try makeSound(rate, level)
            state.withLock {
                // A newer engine may have another rate.
                if $0.run?.id == id, $0.run?.engine == engine { $0.run?.renderer = renderer }
            }
        } catch {
            // For an engine that has halted meanwhile it doesn't matter.
            if end(id, "the sound can't be made", ifEngine: engine) { throw error }
        }
        queue.async { [self] in openIfAllowed() }
    }

    func stop() async {
        if let id = state.withLock({ $0.run?.id }) { end(id, "stopped", fades: true) }
        await settle()
    }

    /// Returns once everything that was queued before has run.
    func settle() async { try? await onQueue {} }

    /// Something that happened outside, for the record.
    func note(_ text: String) {
        guard let time = elapsed else { return }
        record(time, text)
    }

    private var elapsed: Double? {
        let time = now()
        return state.withLock { $0.run.map { time - $0.start } }
    }

    // MARK: On the queue

    private func begin(_ id: Int, _ mode: Mode, _ voice: Voice) throws -> Double {
        // Whatever an earlier run or engine left.
        state.withLock { if $0.run?.id == id { $0.run?.hasEngine = false } }
        hardware.halt()
        guard isGoingOn(id) else { throw Ended() }
        note("before activation: \(Self.types(hardware.outputs()))")
        let rate: Double
        do { rate = try hardware.activate(.study) } catch {
            note("activation failed, code \((error as NSError).code)")
            throw error
        }
        note("after activation: \(Self.types(hardware.outputs()))\(grants())")
        guard isGoingOn(id) else { throw Ended() }
        guard mode != .activation else { return rate }
        // From before the start, because it may halt during that.
        state.withLock { if $0.run?.id == id { $0.run?.hasEngine = true } }
        do { try hardware.play { voice.render(into: $0) } } catch {
            note("engine failed, code \((error as NSError).code)")
            throw error
        }
        note("engine started")
        guard isGoingOn(id) else { throw Ended() }
        return rate
    }

    /// In place of an engine that halted or failed while the run was silent. The voice stays closed until
    /// `openIfAllowed` finds headphones.
    private func restart(_ run: Run) {
        state.withLock { if $0.run?.id == run.id { $0.run?.restartsAt = nil } }
        let rate: Double
        do { rate = try begin(run.id, run.mode, run.voice) } catch {
            return handleHalt(run.id, "engine \(run.engine) failed", engine: run.engine)
        }
        guard run.mode == .sound else { return }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            try? prepare(run.id, engine: run.engine, rate: rate, level: run.level)
        }
    }

    private func isGoingOn(_ id: Int) -> Bool {
        state.withLock { $0.run?.id == id && $0.run?.isOver == false }
    }

    private func openIfAllowed() {
        let changes = state.withLock { $0.changes }
        let outputs = hardware.outputs()
        let time = now()
        let (id, isNew) = state.withLock { state -> (Int?, Bool) in
            // A notice since the look means another look.
            guard let run = state.run, !run.isOver, run.outputs == nil, state.changes == changes
            else { return (nil, false) }
            let isNew = state.run?.see(outputs, at: time) == true
            guard let seen = state.run?.seen, time - seen.since >= Self.steady,
                time - run.start < Self.patience, let renderer = run.renderer
            else { return (nil, isNew) }
            state.run?.outputs = outputs
            run.voice.open(renderer)
            return (run.id, isNew)
        }
        if isNew { note("headphones there, \(Self.types(outputs))") }
        guard let id else { return }
        // iOS moves the sound before it says so.
        guard hardware.outputs() == outputs else {
            end(id, "outputs changed", lingers: true)
            return
        }
        note("sound on, \(Self.types(outputs))")
    }

    private func tickLater(_ id: Int) {
        queue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, state.withLock({ $0.run?.id == id }) else { return }
            tick()
            let goesOn = state.withLock { state in
                guard let run = state.run, run.id == id else { return false }
                return !run.isOver || run.lingersUntil != nil
                    || run.samplesTaken < Self.samples.count
            }
            if goesOn { tickLater(id) }
        }
    }

    /// Takes the samples that are due, looks after the headphones, and ends what has lasted long enough.
    func tick() {
        let time = now()
        guard let run = state.withLock({ $0.run }) else { return }
        let elapsed = time - run.start
        let outputs = hardware.outputs()
        let due = Self.samples.filter { $0 <= elapsed }.count
        if due > run.samplesTaken {
            state.withLock { if $0.run?.id == run.id { $0.run?.samplesTaken = due } }
            let asks = time - run.voice.askedAt < 1 ? "asks for sound" : "asks for nothing"
            let found = "\(Self.types(outputs)), engine \(asks)\(grants())"
            for sample in Self.samples[run.samplesTaken..<due] {
                record(elapsed, "at \(sample) s\(elapsed - sample > 0.3 ? ", LATE" : ""): \(found)")
            }
        }
        guard !run.isOver else {
            if let end = run.lingersUntil, time >= end { finish(run.id) }
            return
        }
        if elapsed >= Self.longest {
            end(run.id, "10 minutes")
        } else if let own = run.outputs {
            if own != outputs { end(run.id, "outputs changed", lingers: true) }
        } else if elapsed >= Self.patience {
            end(run.id, run.mode == .sound ? "no headphones" : "done")
        } else {
            if let due = run.restartsAt, time >= due { restart(run) }
            openIfAllowed()
        }
    }

    /// Only for the present run: a newer one has halted this one already.
    private func finish(_ id: Int) {
        guard let run = state.withLock({ $0.run }), run.id == id else { return }
        if run.fades {
            let start = ContinuousClock.now
            while !run.voice.isSilent, ContinuousClock.now - start < .milliseconds(100) {
                Thread.sleep(forTimeInterval: 0.002)
            }
            let time = Int((ContinuousClock.now - start) / .milliseconds(1))
            note(run.voice.isSilent ? "faded, \(time) ms" : "no fade within \(time) ms")
        }
        state.withLock { if $0.run?.id == id { $0.run?.lingersUntil = nil } }
        hardware.halt()
        hardware.deactivate()
        note("halted and deactivated")
    }

    // MARK: Silence, on any thread

    /// With `lingers` the engine is halted a little later, by `tick`. The sound is silent at once anyway.
    /// With `ifEngine` only if that is still the present engine. Returns whether the run ended by this.
    @discardableResult private func end(
        _ id: Int, _ reason: String, fades: Bool = false, lingers: Bool = false,
        ifEngine engine: Int? = nil
    ) -> Bool {
        let time = now()
        let (isNew, isDue) = state.withLock { state -> (Bool, Bool) in
            guard let run = state.run, run.id == id, engine == nil || engine == run.engine
            else { return (false, false) }
            guard !run.isOver else {
                // A loss during the fade of a stop.
                if !fades { run.voice.mute() }
                // A stop, a call or a reset doesn't wait for an engine that lingers.
                guard run.lingersUntil != nil, !lingers else { return (false, false) }
                state.run?.lingersUntil = nil
                return (false, true)
            }
            if fades { run.voice.fadeOut() } else { run.voice.mute() }
            state.run?.isOver = true
            state.run?.fades = fades && run.outputs != nil
            state.run?.lingersUntil = lingers ? time + Self.linger : nil
            return (true, !lingers)
        }
        if isNew { note("END \(reason)") }
        if isDue { queue.async { [self] in finish(id) } }
        return isNew
    }

    /// A run that was never heard gets a new engine, a few times. Any other ends. Without a number it is the
    /// present engine that halted, with one it is that engine, if it is still the present one.
    private func handleHalt(_ id: Int, _ what: String, engine failed: Int? = nil) {
        enum Next { case none, end, engine(Int) }
        let time = now()
        let next = state.withLock { state -> Next in
            guard let run = state.run, run.id == id,
                failed.map({ $0 == run.engine }) ?? run.hasEngine
            else { return .none }
            state.run?.hasEngine = false
            guard !run.isOver, run.outputs == nil, run.engine < Self.restarts,
                time - run.start < Self.patience
            else { return .end }
            state.run?.engine += 1
            state.run?.restartsAt = time + Self.restartDelay
            // It may have the wrong rate now. Without it nothing can open the voice.
            state.run?.renderer = nil
            return .engine(run.engine + 1)
        }
        switch next {
        case .none: return
        case .end: end(id, what, lingers: isOver(id))
        case .engine(let number):
            note("\(what) while silent, new engine \(number) of \(Self.restarts)")
        }
    }

    private func isOver(_ id: Int) -> Bool {
        state.withLock { $0.run?.id == id && $0.run?.isOver == true }
    }

    /// On the thread of the notice. The sound is silent before this returns.
    private func handle(_ notice: AudioNotice) {
        guard let run = state.withLock({ $0.run }) else { return }
        switch notice {
        case .interruptionEnded: return
        case .interruptionBegan: end(run.id, "interruption")
        case .engineHalted: handleHalt(run.id, "engine halted")
        case .servicesReset: end(run.id, "services reset")
        case .outputsMayHaveChanged:
            let outputs = hardware.outputs()
            let time = now()
            let (own, isNew) = state.withLock { state -> (Outputs?, Bool) in
                state.changes += 1
                guard let run = state.run else { return (nil, false) }
                if run.isOver || run.outputs != nil { return (run.outputs, false) }
                return (nil, state.run?.see(outputs, at: time) == true)
            }
            if isNew { note("headphones there, \(Self.types(outputs))") }
            if let own {
                if own != outputs { end(run.id, "outputs changed", lingers: true) }
            } else {
                queue.async { [self] in openIfAllowed() }
            }
        }
    }

    // MARK: Helpers

    private static func areHeadphones(_ outputs: Outputs) -> Bool {
        !outputs.isEmpty && !outputs.contains(where: \.isBuiltIn)
    }

    /// Never the name or the ID of an output.
    private static func types(_ outputs: Outputs) -> String {
        outputs.isEmpty ? "no output" : outputs.map(\.type).sorted().joined(separator: "+")
    }

    private func onQueue<Value: Sendable>(
        _ work: @escaping @Sendable () throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try work() }) }
        }
    }
}
