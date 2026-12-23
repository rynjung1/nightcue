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

    struct Ended: Error {}

    private struct Run {
        let id: Int
        let mode: Mode
        let start: Double
        let voice: Voice
        var renderer: SoundRenderer?
        /// Where the sound is heard. Nil while it isn't.
        var outputs: Outputs?
        var isOver = false
        var fades = false
        var samplesTaken = 0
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
            state.run = Run(id: state.count, mode: mode, start: time, voice: voice)
            return state.count
        }
        let loudness = mode == .sound ? ", \(Int(level.value)) dBFS" : ""
        record(0, "START \(mode.rawValue)\(loudness), from \(origin)")
        let rate = try await onQueue { try self.begin(id, mode, voice) }
        guard mode == .sound else { return }
        do {
            // Not on the queue: it takes a while, and the silence plays meanwhile.
            let renderer = try makeSound(rate, level)
            state.withLock { if $0.run?.id == id { $0.run?.renderer = renderer } }
        } catch {
            end(id, "the sound can't be made")
            throw error
        }
        try? await onQueue { self.openIfAllowed() }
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
        // Whatever an earlier run left.
        hardware.halt()
        guard isGoingOn(id) else { throw Ended() }
        if ticks { tickLater(id) }
        note("before activation: \(Self.types(hardware.outputs()))")
        let rate: Double
        do { rate = try hardware.activate(.study) } catch {
            note("activation failed, code \((error as NSError).code)")
            end(id, "not activated")
            throw error
        }
        note("after activation: \(Self.types(hardware.outputs()))\(grants())")
        guard isGoingOn(id) else { throw Ended() }
        guard mode != .activation else { return rate }
        do { try hardware.play { voice.render(into: $0) } } catch {
            note("engine failed, code \((error as NSError).code)")
            end(id, "no engine")
            throw error
        }
        note("engine started")
        guard isGoingOn(id) else { throw Ended() }
        return rate
    }

    private func isGoingOn(_ id: Int) -> Bool {
        state.withLock { $0.run?.id == id && $0.run?.isOver == false }
    }

    private func openIfAllowed() {
        let changes = state.withLock { $0.changes }
        let outputs = hardware.outputs()
        guard Self.areHeadphones(outputs) else { return }
        let time = now()
        let id: Int? = state.withLock { state in
            // A notice since the look means another look.
            guard let run = state.run, !run.isOver, run.outputs == nil, state.changes == changes,
                time - run.start < Self.patience, let renderer = run.renderer
            else { return nil }
            state.run?.outputs = outputs
            run.voice.open(renderer)
            return run.id
        }
        guard let id else { return }
        // iOS moves the sound before it says so.
        guard hardware.outputs() == outputs else { return end(id, "outputs changed") }
        note("sound on, \(Self.types(outputs))")
    }

    private func tickLater(_ id: Int) {
        queue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, state.withLock({ $0.run?.id == id }) else { return }
            tick()
            let goesOn = state.withLock { state in
                guard let run = state.run, run.id == id else { return false }
                return !run.isOver || run.samplesTaken < Self.samples.count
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
            record(elapsed, "\(Self.types(outputs)), engine \(asks)\(grants())")
        }
        guard !run.isOver else { return }
        if elapsed >= Self.longest {
            end(run.id, "10 minutes")
        } else if let own = run.outputs {
            if own != outputs { end(run.id, "outputs changed") }
        } else if elapsed >= Self.patience {
            end(run.id, run.mode == .sound ? "no headphones" : "done")
        } else {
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
        hardware.halt()
        hardware.deactivate()
        note("halted and deactivated")
    }

    // MARK: Silence, on any thread

    private func end(_ id: Int, _ reason: String, fades: Bool = false) {
        let hasEnded = state.withLock { state in
            guard let run = state.run, run.id == id, !run.isOver else { return false }
            if fades { run.voice.fadeOut() } else { run.voice.mute() }
            state.run?.isOver = true
            state.run?.fades = fades && run.outputs != nil
            return true
        }
        guard hasEnded else {
            // A loss during the fade of a stop.
            if !fades { state.withLock { if $0.run?.id == id { $0.run?.voice.mute() } } }
            return
        }
        note("END \(reason)")
        queue.async { [self] in finish(id) }
    }

    /// On the thread of the notice. The sound is silent before this returns.
    private func handle(_ notice: AudioNotice) {
        guard let run = state.withLock({ $0.run }) else { return }
        switch notice {
        case .interruptionEnded: return
        case .interruptionBegan: end(run.id, "interruption")
        case .engineHalted: end(run.id, "engine halted")
        case .servicesReset: end(run.id, "services reset")
        case .outputsMayHaveChanged:
            let outputs = hardware.outputs()
            let own = state.withLock { state in
                state.changes += 1
                return state.run?.id == run.id ? state.run?.outputs : nil
            }
            if let own {
                if own != outputs { end(run.id, "outputs changed") }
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
