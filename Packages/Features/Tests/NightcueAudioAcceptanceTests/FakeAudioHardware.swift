import Accelerate
import Foundation
import NightcueCore
import NightcueTestSupport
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
    enum HangingCall { case activate, play, halt, deactivate, outputs, otherAudio }
    private struct Hanging {
        let call: HangingCall
        let end: ContinuousClock.Instant
        /// How many of these calls still come back.
        var skips: Int
        /// Whether only one of them hangs.
        let isSingle: Bool
        var hasBegun = false
    }
    typealias Render = @Sendable (UnsafeMutableBufferPointer<Float>) -> Void

    /// A sound that was started, and how many of its frames were rendered.
    private final class Playing: Sendable {
        let engine: Int
        let render: Render
        let frames = Mutex(0)
        /// The last second of it.
        let recent = Mutex<[Float]>([])
        /// The frame at which it was first more than digital silence.
        let firstSound = Mutex<Int?>(nil)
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
        var isOtherAudioPlaying = false
        /// Whether anything but digital silence was rendered.
        var hasSounded = false
        var enginesHeard: Set<Int> = []
        var lastSounded: ContinuousClock.Instant?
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
    private enum Held { case next, now }
    private let held = Mutex<Held?>(nil)
    /// One at a time, as on the audio thread.
    private let rendering = Mutex(())

    /// By how many seconds one that plays in real time has fallen behind in all, at most. Its sound then rises
    /// more slowly than the module makes it rise.
    static let longestDelay = Mutex(0.0)

    /// Renders about twice as fast as a real one, unless a test needs the real time. Then never faster, also
    /// after a delay.
    init(inRealTime: Bool = false) {
        let audioThread = Thread { [weak self] in
            var next = Date.now
            var behind = 0.0
            while self?.renderByItself() != nil {
                next += 0.01
                if inRealTime, next < .now {
                    behind += Date.now.timeIntervalSince(next)
                    Self.longestDelay.withLock { $0 = max($0, behind) }
                }
                next = max(next, .now)
                if inRealTime {
                    Thread.sleep(until: next)
                } else {
                    Thread.sleep(forTimeInterval: 0.005)
                }
            }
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
        noteTheThread()
        waitIfHanging(.outputs)
        let answer = state.withLock { $0.outputs }
        let isHeld = held.withLock { held in
            guard held == .next else { return false }
            held = .now
            return true
        }
        let end = ContinuousClock.now + .seconds(8)
        while isHeld, held.withLock({ $0 == .now }), .now < end {
            Thread.sleep(forTimeInterval: 0.005)
        }
        return answer
    }

    func isOtherAudioPlaying() -> Bool {
        noteTheThread()
        waitIfHanging(.otherAudio)
        return state.withLock { $0.isOtherAudioPlaying }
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
        let hangs = hanging.withLock { hanging in
            guard let now = hanging, now.call == call, !(now.isSingle && now.hasBegun) else {
                return false
            }
            guard now.skips == 0 else {
                hanging?.skips -= 1
                return false
            }
            hanging?.hasBegun = true
            return true
        }
        while hangs, let hanging = hanging.withLock({ $0 }), .now < hanging.end {
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    private func note(_ call: Call) {
        noteTheThread()
        state.withLock { $0.calls.append(call) }
    }

    private func noteTheThread() {
        if Thread.isMainThread { state.withLock { $0.mainThreadCalls += 1 } }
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

    /// When anything but digital silence was last rendered. A busy Mac delays a test, but not this.
    var lastSounded: ContinuousClock.Instant? { state.withLock { $0.lastSounded } }

    /// From here on `hasSounded` counts anew.
    func forgetSounds() {
        rendering.withLock { _ in state.withLock { $0.hasSounded = false } }
    }

    /// Another app starts or stops playing, and nobody says so.
    func playOtherAudio(_ plays: Bool) { state.withLock { $0.isOtherAudioPlaying = plays } }

    /// It asks again, as if nothing had been.
    func goOnAfterStall() { state.withLock { $0.isStalled = false } }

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
    /// The next `skips` calls still do, and with `once` only one call hangs.
    func hang(in call: HangingCall, after skips: Int = 0, once: Bool = false) {
        hanging.withLock {
            $0 = Hanging(call: call, end: .now + .seconds(8), skips: skips, isSingle: once)
        }
    }

    /// The next answer to `outputs()` is true when it is read, and comes only at `releaseAnswer`.
    func holdNextAnswer() { held.withLock { $0 = .next } }
    func releaseAnswer() { held.withLock { $0 = nil } }
    var isHoldingAnswer: Bool { held.withLock { $0 == .now } }

    var isHanging: Bool { hanging.withLock { $0?.hasBegun == true } }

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

    private func renderEach(frames: Int) -> [(first: Int, output: [Float], firstSound: Int?)] {
        rendering.withLock { _ in
            let sounds = state.withLock { $0.sounds }
            let parts = sounds.map { sound in
                let first = sound.frames.withLock { count in
                    defer { count += frames }
                    return count
                }
                let output = Self.samples(of: sound.render, frames)
                sound.recent.withLock {
                    $0 += output
                    // Not every time: moving a second of sound every 10 ms is too much for a slow machine.
                    if $0.count > 2 * Int(Self.rate) { $0 = Array($0.suffix(Int(Self.rate))) }
                }
                let firstSound = sound.firstSound.withLock { known in
                    known = known ?? output.firstIndex { $0 != 0 }.map { first + $0 }
                    return known
                }
                return (first: first, output: output, firstSound: firstSound)
            }
            for (sound, part) in zip(sounds, parts) where part.output.contains(where: { $0 != 0 }) {
                state.withLock {
                    $0.hasSounded = true
                    $0.enginesHeard.insert(sound.engine)
                    $0.lastSounded = .now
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

    /// What was rendered last, up to a second, of a sound that began at the beginning of a signature. Frame `n`
    /// of `output` is sample `start + n` of the loop. Nil if nothing plays. Waits until there is enough to
    /// recognise. Unlike `heard` it renders nothing, so a slow rise goes on in its own time.
    func recent() async -> (id: SignatureID, samples: [Float], start: Int, output: [Float])? {
        for _ in 0..<200 {
            guard let sound = state.withLock({ $0.sounds.last }) else { return nil }
            let (output, end, firstSound) = rendering.withLock { _ in
                (
                    Array(sound.recent.withLock { $0 }.suffix(Int(Self.rate))),
                    sound.frames.withLock { $0 },
                    sound.firstSound.withLock { $0 }
                )
            }
            if let firstSound, end - firstSound >= 9_600,
                let found = Heard.begun(output, firstSound: firstSound - (end - output.count))
            {
                return (found.id, found.samples, found.start, output)
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return (SignatureID(rawValue: "unknown"), [], 0, [])
    }

    /// The sound of now with the gain it has reached, or nil if nothing sounds.
    func soundingNow() async -> SoundingSound? {
        guard let (id, samples, start, output) = await recent() else { return nil }
        // The last 10 ms in which the signature itself isn't silent.
        for piece in stride(from: output.count - 480, through: 0, by: -480) {
            let isClear = (0..<480).contains {
                abs(samples[(start + piece + $0) % samples.count]) > 0.01
            }
            guard isClear else { continue }
            // It has ended, and only its engine still runs for a moment.
            if output[piece..<piece + 480].allSatisfy({ $0 == 0 }) { return nil }
            let gain = Heard.gain(of: output[piece..<piece + 480], samples, at: start + piece)
            return SoundingSound(
                signature: id, level: DBFS(value: gain > 0 ? 20 * log10(gain) : -160))
        }
        return SoundingSound(signature: id, level: DBFS(value: -160))
    }

    /// What is heard now, in half a second: each signature with its gain.
    func heard() -> [Heard] {
        renderEach(frames: Int(0.5 * Self.rate)).compactMap { first, output, firstSound in
            // Leave out the soft start.
            let output = Array(output.dropFirst(1_000))
            guard output.contains(where: { $0 != 0 }) else { return nil }
            return Heard.recognise(
                output, expectedAt: first + 1_000,
                sinceItBegan: firstSound.map { first + 1_000 - $0 })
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

    /// The energy of all samples before each one, in a loop that is played twice.
    private static let energies: [SignatureID: [Double]] = Dictionary(
        uniqueKeysWithValues: sounds.map { id, samples in
            var sum = 0.0
            var sums = [0.0]
            sums.reserveCapacity(2 * samples.count + 1)
            for sample in samples + samples {
                sum += Double(sample) * Double(sample)
                sums.append(sum)
            }
            return (id, sums)
        })

    /// Makes the sounds to compare with, so that no measured time includes it.
    static func prepare() { _ = (sounds.count, energies.count) }

    /// `position` is where a loop would be that began with the engine, and `age` is how many frames ago it was
    /// first heard. One that is somewhere else is searched, which takes much longer.
    static func recognise(
        _ output: [Float], expectedAt position: Int, sinceItBegan age: Int? = nil
    ) -> Heard {
        for (id, samples) in sounds {
            var places = [position]
            if let age {
                let silent = samples.firstIndex { $0 != 0 } ?? 0
                // The first samples may be too quiet to come through.
                places += (-4...4).map { max(0, silent + $0 + age) }
            }
            for place in places {
                let fit = fit(output[...], samples, at: place)
                if fit.error < 0.001 {
                    return Heard(signature: id, gain: fit.gain, isSteady: true)
                }
            }
        }
        // The loudest piece: a signature is almost silent in places, where any would fit.
        let length = min(4_800, output.count)
        let loudest = stride(from: 0, through: output.count - length, by: 480).max {
            energy(output[$0..<$0 + length]) < energy(output[$1..<$1 + length])
        }
        let piece = output[(loudest ?? 0)..<(loudest ?? 0) + length]
        var best: (error: Double, id: SignatureID, samples: [Float], position: Int)?
        for (id, samples) in sounds {
            let position = bestPosition(of: Array(piece), in: samples, id)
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
        for start in [start, bestPosition(of: output, in: best.samples, best.id)] {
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

    /// The signature that began at the frame `firstSound` of the output, which may be negative, and the place in
    /// its loop where the output begins. Nil if none fits.
    static func begun(
        _ output: [Float], firstSound: Int
    ) -> (id: SignatureID, samples: [Float], start: Int)? {
        let length = min(4_800, output.count)
        let loudest = stride(from: 0, through: output.count - length, by: 480).max {
            energy(output[$0..<$0 + length]) < energy(output[$1..<$1 + length])
        }
        guard let loudest, length > 0 else { return nil }
        let piece = output[loudest..<loudest + length]
        var best: (error: Double, id: SignatureID, samples: [Float], start: Int)?
        for (id, samples) in sounds {
            let silent = samples.firstIndex { $0 != 0 } ?? 0
            // The first samples may be too quiet to come through.
            for shift in -4...4 {
                let start = silent + shift - firstSound + samples.count
                let error = fit(piece, samples, at: start + loudest).error
                if error < best?.error ?? 0.01 { best = (error, id, samples, start) }
            }
        }
        return best.map { ($0.id, $0.samples, $0.start) }
    }

    /// The gain of a piece whose place in the loop is known.
    static func gain(of output: ArraySlice<Float>, _ samples: [Float], at position: Int) -> Double {
        fit(output, samples, at: position).gain
    }

    private static func energy(_ piece: ArraySlice<Float>) -> Double {
        vDSP.sumOfSquares(vDSP.floatToDouble(piece))
    }

    /// The gain that explains the output best, and the part of its energy that is left over.
    private static func fit(
        _ output: ArraySlice<Float>, _ samples: [Float], at position: Int
    ) -> (gain: Double, error: Double) {
        var (both, own, all) = (0.0, 0.0, 0.0)
        var (rest, place) = (output, position % samples.count)
        // One stretch for each time the loop begins again.
        while !rest.isEmpty {
            let length = min(rest.count, samples.count - place)
            let part = vDSP.floatToDouble(rest.prefix(length))
            let sample = vDSP.floatToDouble(samples[place..<place + length])
            both += vDSP.dot(sample, part)
            own += vDSP.sumOfSquares(sample)
            all += vDSP.sumOfSquares(part)
            rest = rest.dropFirst(length)
            place = 0
        }
        guard own > 0, all > 0 else { return (0, 1) }
        return (both / own, 1 - both * both / own / all)
    }

    /// Where in the loop the piece fits best.
    private static func bestPosition(
        of piece: [Float], in samples: [Float], _ id: SignatureID
    ) -> Int {
        guard let sums = energies[id] else { return 0 }
        let looped = samples + (0..<piece.count).map { samples[$0 % samples.count] }
        let count = samples.count
        let products = vDSP.floatToDouble(vDSP.correlate(looped, withKernel: piece).prefix(count))
        let own = vDSP.subtract(sums[piece.count..<piece.count + count], sums[0..<count])
        // Its square with its sign, so that the opposite of the sound doesn't count.
        let squares = vDSP.multiply(products, vDSP.absolute(products))
        let scores = vDSP.divide(squares, vDSP.threshold(own, to: 1e-9, with: .clampToThreshold))
        return Int(vDSP.indexOfMaximum(scores).0)
    }
}

/// Runs a call on a thread of its own, so that a busy Mac can't delay it.
final class OwnThread: TaskExecutor {
    private let queue = DispatchQueue(label: "test.own-thread")

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }

    /// Makes the call, and doesn't wait for anything.
    static func begin<Value: Sendable>(
        _ body: @escaping @Sendable () async -> Value
    ) -> Task<Value, Never> {
        Task(executorPreference: OwnThread()) { await body() }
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
