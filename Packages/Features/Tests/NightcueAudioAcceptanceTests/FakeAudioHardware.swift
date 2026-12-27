import Accelerate
import Foundation
import NightcueCore
import Synchronization

@testable import NightcueAudio

/// A pretend iPhone with earbuds in. It notes every call. Like a real one it renders all the time, in small
/// pieces and on a thread of its own, and a test may render more.
final class FakeAudioHardware: AudioHardware {
    static let rate = 48_000.0
    static let speaker = AudioOutput(type: "Speaker", id: "speaker")
    static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")
    static let otherEarbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "other earbuds")

    enum Call: Equatable { case activate(AudioUse), play, halt, deactivate }
    struct Refused: Error {}
    enum HangingCall { case activate, play, halt, deactivate, outputs }
    private struct Hanging {
        let call: HangingCall
        let end: ContinuousClock.Instant
    }
    typealias Render = @Sendable (UnsafeMutableBufferPointer<Float>) -> Void

    /// A sound that was started, and how many of its frames were rendered.
    private final class Playing: Sendable {
        let engine: Int
        let render: Render
        let frames = Mutex(0)
        init(_ engine: Int, _ render: @escaping Render) {
            self.engine = engine
            self.render = render
        }
    }

    private struct State {
        var calls: [Call] = []
        var mainThreadCalls = 0
        var outputs: Set<AudioOutput> = [FakeAudioHardware.earbuds]
        /// Two if one was started over another.
        var sounds: [Playing] = []
        /// The number of the engine that was started last.
        var engine = 0
        var isStalled = false
        /// Whether anything but digital silence was rendered.
        var hasSounded = false
        var enginesHeard: Set<Int> = []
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
    private let hanging = Mutex<Hanging?>(nil)
    /// One at a time, as on the audio thread.
    private let rendering = Mutex(())

    init() {
        let audioThread = Thread { [weak self] in
            while self?.renderByItself() != nil { Thread.sleep(forTimeInterval: 0.005) }
        }
        audioThread.qualityOfService = .userInteractive
        audioThread.start()
    }

    private func renderByItself() {
        if !state.withLock({ $0.isStalled }) { _ = renderEach(frames: 480) }
    }

    // MARK: AudioHardware

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }

    func outputs() -> Set<AudioOutput> {
        waitIfHanging(.outputs)
        return state.withLock { $0.outputs }
    }

    func activate(_ use: AudioUse) throws -> Double {
        note(.activate(use))
        let during = state.withLock { state in
            defer { state.duringActivation = nil }
            return state.duringActivation
        }
        during?()
        waitIfHanging(.activate)
        try state.withLock {
            if $0.refusesActivation { throw Refused() }
            $0.isActive = true
        }
        return Self.rate
    }

    func play(_ engine: Int, _ render: @escaping Render) throws {
        note(.play)
        let during = try state.withLock { state in
            state.engine = engine
            if state.refusesPlay || !state.isActive { throw Refused() }
            state.sounds.append(Playing(engine, render))
            return state.duringPlay
        }
        during?()
        waitIfHanging(.play)
    }

    func halt() {
        note(.halt)
        let during = state.withLock { state in
            defer { state.duringHalt = nil }
            return state.duringHalt
        }
        during?()
        waitIfHanging(.halt)
        // Like a real one, it waits for the audio thread.
        rendering.withLock { _ in
            state.withLock {
                $0.sounds = []
                $0.haltedAt = .now
            }
        }
    }

    func deactivate() {
        note(.deactivate)
        waitIfHanging(.deactivate)
        state.withLock { $0.isActive = false }
    }

    /// `play` hangs after its engine has begun to ask for sound, the others before they do anything.
    private func waitIfHanging(_ call: HangingCall) {
        while let hanging = hanging.withLock({ $0 }), hanging.call == call, .now < hanging.end {
            Thread.sleep(forTimeInterval: 0.005)
        }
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

    /// Whether anything but digital silence was rendered since the start of the test.
    var hasSounded: Bool { state.withLock { $0.hasSounded } }

    /// The engines that rendered anything but digital silence since the start of the test.
    var enginesHeard: Set<Int> { state.withLock { $0.enginesHeard } }

    /// From here on `hasSounded` counts anew.
    func forgetSounds() {
        rendering.withLock { _ in state.withLock { $0.hasSounded = false } }
    }

    /// The engine stops asking for sound, and nobody says so.
    func stall() {
        state.withLock { $0.isStalled = true }
        rendering.withLock { _ in }
    }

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

    /// From now on this call to iOS doesn't come back, until `goOn`. After 8 s it does, so that no test hangs.
    func hang(in call: HangingCall) {
        hanging.withLock { $0 = Hanging(call: call, end: .now + .seconds(8)) }
    }

    func goOn() { hanging.withLock { $0 = nil } }

    /// Reports it at once, on this thread, as iOS does.
    func send(_ notice: AudioNotice) {
        let handler = state.withLock { $0.handler }
        handler?(notice)
    }

    /// The engine that was started last. Each has a number of its own.
    var engine: Int { state.withLock { $0.engine } }

    /// The present engine stops by itself, as for a new output.
    func reportHalt() { send(.engineHalted(engine)) }

    /// iOS already uses another output, but its notice is still on the way.
    func changeWithoutNotice(to outputs: AudioOutput...) {
        state.withLock { $0.outputs = Set(outputs) }
    }

    func changeWithoutNotice(to outputs: Set<AudioOutput>) {
        state.withLock { $0.outputs = outputs }
    }

    func change(to output: AudioOutput) {
        changeWithoutNotice(to: output)
        send(.outputsMayHaveChanged)
    }

    /// The sum of every sound that plays.
    func render(seconds: Double) -> [Float] {
        let frames = Int(seconds * Self.rate)
        var sum = [Float](repeating: 0, count: frames)
        for part in renderEach(frames: frames) {
            for frame in sum.indices { sum[frame] += part.output[frame] }
        }
        return sum
    }

    private func renderEach(frames: Int) -> [(first: Int, output: [Float])] {
        rendering.withLock { _ in
            let sounds = state.withLock { $0.sounds }
            let parts = sounds.map { sound in
                let first = sound.frames.withLock { count in
                    defer { count += frames }
                    return count
                }
                return (first, Self.samples(of: sound.render, frames))
            }
            for (sound, part) in zip(sounds, parts) where part.1.contains(where: { $0 != 0 }) {
                state.withLock {
                    $0.hasSounded = true
                    $0.enginesHeard.insert(sound.engine)
                }
            }
            return parts
        }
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

    /// What is heard now, in half a second: each signature with its gain.
    func heard() -> [Heard] {
        renderEach(frames: Int(0.5 * Self.rate)).compactMap { first, output in
            // Leave out the soft start.
            let output = Array(output.dropFirst(1_000))
            guard output.contains(where: { $0 != 0 }) else { return nil }
            return Heard.recognise(output, expectedAt: first + 1_000)
        }
    }
}

/// A signature, recognised by comparing the output with the sounds themselves.
struct Heard {
    let signature: SignatureID
    /// At the end of the output.
    let gain: Double
    /// Whether the gain was the same all the time.
    let isSteady: Bool

    /// Made once, because that takes a while.
    private static let sounds: [(id: SignatureID, samples: [Float])] =
        (SignatureCatalog.subjects + [SignatureCatalog.control]).compactMap { id in
            SignatureCatalog.samples(for: id, sampleRate: FakeAudioHardware.rate).map { (id, $0) }
        }

    /// `position` is where a loop would be that began with the engine. One that is somewhere else is searched.
    static func recognise(_ output: [Float], expectedAt position: Int) -> Heard {
        for (id, samples) in sounds {
            let fit = fit(output[...], samples, at: position)
            if fit.error < 0.001 { return Heard(signature: id, gain: fit.gain, isSteady: true) }
        }
        // The loudest piece: a signature is almost silent in places, where any would fit.
        let length = min(4_800, output.count)
        let loudest = stride(from: 0, through: output.count - length, by: 480).max {
            energy(output[$0..<$0 + length]) < energy(output[$1..<$1 + length])
        }
        let piece = output[(loudest ?? 0)..<(loudest ?? 0) + length]
        var best: (error: Double, id: SignatureID, samples: [Float], position: Int)?
        for (id, samples) in sounds {
            let position = bestPosition(of: Array(piece), in: samples)
            let error = fit(piece, samples, at: position).error
            if error < best?.error ?? 0.01 { best = (error, id, samples, position) }
        }
        let unknown = Heard(signature: SignatureID(rawValue: "unknown"), gain: 0, isSteady: false)
        guard let best else {
            return unknown
        }
        let count = best.samples.count
        let start = ((best.position - piece.startIndex) % count + count) % count
        // A tone that comes twice fits in two places. All of the output fits in one, if it is steady.
        for start in [start, bestPosition(of: output, in: best.samples)] {
            let all = fit(output[...], best.samples, at: start)
            if all.error < 0.001 {
                return Heard(signature: best.id, gain: all.gain, isSteady: true)
            }
        }
        let end = output.suffix(length)
        // It ended, so it isn't heard now.
        guard end.contains(where: { $0 != 0 }) else { return unknown }
        let last = fit(end, best.samples, at: start + end.startIndex)
        let gain = last.error < 0.01 ? last.gain : fit(piece, best.samples, at: best.position).gain
        return Heard(signature: best.id, gain: gain, isSteady: false)
    }

    private static func energy(_ piece: ArraySlice<Float>) -> Double {
        piece.reduce(0) { $0 + Double($1) * Double($1) }
    }

    /// The gain that explains the output best, and the part of its energy that is left over.
    private static func fit(
        _ output: ArraySlice<Float>, _ samples: [Float], at position: Int
    ) -> (gain: Double, error: Double) {
        var (both, own, all) = (0.0, 0.0, 0.0)
        for (index, value) in output.enumerated() {
            let sample = Double(samples[(position + index) % samples.count])
            both += sample * Double(value)
            own += sample * sample
            all += Double(value) * Double(value)
        }
        guard own > 0, all > 0 else { return (0, 1) }
        return (both / own, 1 - both * both / own / all)
    }

    /// Where in the loop the piece fits best.
    private static func bestPosition(of piece: [Float], in samples: [Float]) -> Int {
        let looped = samples + (0..<piece.count).map { samples[$0 % samples.count] }
        let products = vDSP.correlate(looped, withKernel: piece)
        var energy = looped.prefix(piece.count).reduce(0.0) { $0 + Double($1) * Double($1) }
        var best = (score: 0.0, position: 0)
        for position in samples.indices {
            let product = Double(products[position])
            if product > 0, energy > 1e-9, product * product / energy > best.score {
                best = (product * product / energy, position)
            }
            let (old, new) = (Double(looped[position]), Double(looped[position + piece.count]))
            energy += new * new - old * old
        }
        return best.position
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
