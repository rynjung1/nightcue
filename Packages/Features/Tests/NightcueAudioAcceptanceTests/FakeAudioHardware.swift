import Foundation
import NightcueCore
import Synchronization

@testable import NightcueAudio

/// A pretend iPhone. It renders only when a test asks, and notes every call.
final class FakeAudioHardware: AudioHardware {
    static let rate = 48_000.0
    static let speaker = AudioOutput(type: "Speaker", id: "speaker")
    static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")

    enum Call: Equatable { case activate(AudioUse), play, halt, deactivate }
    struct Refused: Error {}
    typealias Render = @Sendable (UnsafeMutableBufferPointer<Float>) -> Void

    private struct State {
        var calls: [Call] = []
        var mainThreadCalls = 0
        var outputs: Set<AudioOutput> = [FakeAudioHardware.speaker]
        /// The sound and how many of its frames were rendered. Two if one was started over another.
        var sounds: [(render: Render, frames: Int)] = []
        var isActive = false
        var haltedAt: ContinuousClock.Instant?
        var refusesActivation = false
        var refusesPlay = false
        var duringPlay: (@Sendable () -> Void)?
        /// Each runs once, inside the call and before it takes effect.
        var duringActivation: (@Sendable () -> Void)?
        var duringHalt: (@Sendable () -> Void)?
        var handler: (@Sendable (AudioNotice) -> Void)?
    }
    private let state = Mutex(State())
    /// One at a time, as on the audio thread.
    private let rendering = Mutex(())

    // MARK: AudioHardware

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }

    func outputs() -> Set<AudioOutput> { state.withLock { $0.outputs } }

    func activate(_ use: AudioUse) throws -> Double {
        note(.activate(use))
        let during = state.withLock { state in
            defer { state.duringActivation = nil }
            return state.duringActivation
        }
        during?()
        try state.withLock {
            if $0.refusesActivation { throw Refused() }
            $0.isActive = true
        }
        return Self.rate
    }

    func play(_ render: @escaping Render) throws {
        note(.play)
        let during = try state.withLock { state in
            if state.refusesPlay || !state.isActive { throw Refused() }
            state.sounds.append((render, 0))
            return state.duringPlay
        }
        during?()
    }

    func halt() {
        note(.halt)
        let during = state.withLock { state in
            defer { state.duringHalt = nil }
            return state.duringHalt
        }
        during?()
        state.withLock {
            $0.sounds = []
            $0.haltedAt = .now
        }
    }

    func deactivate() {
        note(.deactivate)
        state.withLock { $0.isActive = false }
    }

    private func note(_ call: Call) {
        let isMain = Thread.isMainThread
        state.withLock {
            $0.calls.append(call)
            if isMain { $0.mainThreadCalls += 1 }
        }
    }

    // MARK: For the tests

    var calls: [Call] { state.withLock { $0.calls } }
    var mainThreadCalls: Int { state.withLock { $0.mainThreadCalls } }
    /// When `halt` was last called. A busy Mac delays a test, but not this.
    var haltedAt: ContinuousClock.Instant? { state.withLock { $0.haltedAt } }
    var isActive: Bool { state.withLock { $0.isActive } }
    var soundCount: Int { state.withLock { $0.sounds.count } }

    func refuse(activation: Bool = false, play: Bool = false) {
        state.withLock {
            $0.refusesActivation = activation
            $0.refusesPlay = play
        }
    }

    func whilePlayRuns(_ body: (@Sendable () -> Void)?) {
        state.withLock { $0.duringPlay = body }
    }

    func onceDuringActivation(_ body: @escaping @Sendable () -> Void) {
        state.withLock { $0.duringActivation = body }
    }

    func onceDuringHalt(_ body: @escaping @Sendable () -> Void) {
        state.withLock { $0.duringHalt = body }
    }

    /// Reports it at once, on this thread, as iOS does.
    func send(_ notice: AudioNotice) {
        let handler = state.withLock { $0.handler }
        handler?(notice)
    }

    /// iOS already uses another output, but its notice is still on the way.
    func changeWithoutNotice(to output: AudioOutput) {
        state.withLock { $0.outputs = [output] }
    }

    func change(to output: AudioOutput) {
        changeWithoutNotice(to: output)
        send(.outputsMayHaveChanged)
    }

    /// The sum of every sound that plays.
    func render(seconds: Double) -> [Float] {
        let frames = Int(seconds * Self.rate)
        let sounds = state.withLock { state in
            let sounds = state.sounds
            for index in state.sounds.indices { state.sounds[index].frames += frames }
            return sounds
        }
        var sum = [Float](repeating: 0, count: frames)
        for sound in sounds {
            let part = rendering.withLock { _ in Self.samples(of: sound.render, frames) }
            for frame in sum.indices { sum[frame] += part[frame] }
        }
        return sum
    }

    private static func samples(of render: Render, _ frames: Int) -> [Float] {
        var output: [Float] = []
        while output.count < frames {
            var buffer = [Float](repeating: 0.7, count: min(480, frames - output.count))
            buffer.withUnsafeMutableBufferPointer { render($0) }
            output += buffer
        }
        return output
    }

    /// What is heard now: each signature with its gain, by comparing the output with the sounds.
    func heard() -> [(signature: SignatureID, gain: Double)] {
        let frames = Int(0.5 * Self.rate)
        let sounds = state.withLock { state in
            let sounds = state.sounds
            for index in state.sounds.indices { state.sounds[index].frames += frames }
            return sounds
        }
        return sounds.compactMap { sound in
            // Leave out the soft start.
            let output = Self.samples(of: sound.render, frames).dropFirst(1_000)
            guard output.contains(where: { $0 != 0 }) else { return nil }
            for id in SignatureCatalog.subjects + [SignatureCatalog.control] {
                guard let samples = SignatureCatalog.samples(for: id, sampleRate: Self.rate) else {
                    continue
                }
                var both = 0.0
                var own = 0.0
                var error = 0.0
                for (index, value) in output.enumerated() {
                    let sample = Double(samples[(sound.frames + 1_000 + index) % samples.count])
                    both += sample * Double(value)
                    own += sample * sample
                    error += Double(value) * Double(value)
                }
                guard own > 0, error - both * both / own < error * 0.001 else { continue }
                return (id, both / own)
            }
            return (SignatureID(rawValue: "unknown"), 0)
        }
    }
}

/// Runs a call on a thread of its own, so that a busy Mac can't delay it.
final class OwnThread: TaskExecutor {
    private let queue = DispatchQueue(label: "test.own-thread")

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }

    /// Makes the call, and returns once it waits for something.
    static func call<Value: Sendable>(
        _ body: @escaping @Sendable () async -> Value
    ) -> Task<Value, Never> {
        let thread = OwnThread()
        let task = Task(executorPreference: thread) { await body() }
        thread.queue.sync {}
        return task
    }
}
