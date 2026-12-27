import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// Hardware with earbuds in, whose calls a test can hold up or change something in. It renders by itself, like
/// the iPhone.
final class BenchHardware: AudioHardware {
    struct State {
        var outputs: Set<AudioOutput> = [AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")]
        var handler: (@Sendable (AudioNotice) -> Void)?
        var render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?
        var isActive = false
        /// Every halt of an engine.
        var halts: [ContinuousClock.Instant] = []
        var duringActivation: (@Sendable () -> Void)?
        var duringPlay: (@Sendable () -> Void)?
        /// Runs once, in the next halt.
        var duringHalt: (@Sendable () -> Void)?
        var deactivations = 0
        var rate = 48_000.0
        var activations = 0
        var plays = 0
        /// The number of the engine that was started last.
        var engine = 0
        /// Runs once, after the next look has read the outputs and before it returns them.
        var duringLook: (@Sendable () -> Void)?
        var failingPlays = 0
        var failingActivations = 0
        /// What every activation throws.
        var activationError: (any Error)?
        /// What every start of an engine throws, after `duringPlay`.
        var playError: (any Error)?
        /// Whether an engine was started over another.
        var hadTwoEngines = false
        /// What the next looks at the outputs find, before `outputs`.
        var looks: [Set<AudioOutput>] = []
        /// Whether the engine doesn't ask for sound.
        var isStalled = false
        var isOtherAudioPlaying = false
        /// How much was asked for since the last engine was started. A sound can't have risen for longer.
        var frames = 0
        /// The loudest sample that was ever rendered.
        var loudest: Float = 0
    }
    let state = Mutex(State())
    /// One at a time, as on the audio thread.
    private let rendering = Mutex(())

    init() {
        let audioThread = Thread { [weak self] in
            while let self {
                if !self.state.withLock({ $0.isStalled }) { _ = self.render(480) }
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
        audioThread.qualityOfService = .userInteractive
        audioThread.start()
    }

    private func render(_ frames: Int) -> Float { samples(frames).map(abs).max() ?? 0 }

    /// The next frames of the sound that plays.
    func samples(_ frames: Int) -> [Float] {
        rendering.withLock { _ in
            let next = state.withLock { state in
                if state.render != nil { state.frames += frames }
                return state.render
            }
            guard let render = next else { return [] }
            var buffer = [Float](repeating: 0.7, count: frames)
            buffer.withUnsafeMutableBufferPointer { render($0) }
            let peak = buffer.map(abs).max() ?? 0
            state.withLock { $0.loudest = max($0.loudest, peak) }
            return buffer
        }
    }

    /// Lets the sound go on by so many frames. In pieces, so that a slow machine is no standstill for the gate.
    /// Meanwhile the audio thread adds nothing.
    func goOn(frames: Int) {
        state.withLock { $0.isStalled = true }
        for _ in 0..<frames / 4_800 { _ = render(4_800) }
        state.withLock { $0.isStalled = false }
    }

    /// Waits until everything is off, for as long as a slow machine may need.
    func waitUntilOff() async throws {
        for _ in 0..<1_000 where !isOff { try await Task.sleep(for: .milliseconds(5)) }
    }

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }
    func outputs() -> Set<AudioOutput> {
        let (outputs, during) = state.withLock { state in
            defer { state.duringLook = nil }
            return (
                state.looks.isEmpty ? state.outputs : state.looks.removeFirst(), state.duringLook
            )
        }
        during?()
        return outputs
    }
    func isOtherAudioPlaying() -> Bool { state.withLock { $0.isOtherAudioPlaying } }
    func activate(_ use: AudioUse) throws -> Double {
        state.withLock { $0.duringActivation }?()
        return try state.withLock {
            if let error = $0.activationError { throw error }
            if $0.failingActivations > 0 {
                $0.failingActivations -= 1
                throw AudioRefusal.silentEngine
            }
            $0.isActive = true
            $0.activations += 1
            return $0.rate
        }
    }
    func play(
        _ engine: Int, _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void
    ) throws {
        try state.withLock {
            $0.engine = engine
            $0.plays += 1
            if $0.failingPlays > 0 {
                $0.failingPlays -= 1
                throw AudioRefusal.silentEngine
            }
            if $0.render != nil { $0.hadTwoEngines = true }
            $0.render = render
            $0.frames = 0
        }
        state.withLock { $0.duringPlay }?()
        if let error = state.withLock({ $0.playError }) { throw error }
    }
    func halt() {
        let during = state.withLock { state in
            defer { state.duringHalt = nil }
            return state.duringHalt
        }
        during?()
        rendering.withLock { _ in
            state.withLock {
                if $0.render != nil { $0.halts.append(.now) }
                $0.render = nil
            }
        }
    }
    func deactivate() {
        state.withLock {
            $0.isActive = false
            $0.deactivations += 1
        }
    }

    func send(_ notice: AudioNotice) { state.withLock { $0.handler }?(notice) }

    var engine: Int { state.withLock { $0.engine } }
    /// The present engine stops by itself.
    func reportHalt() { send(.engineHalted(engine)) }

    /// The loudest sample of the next 100 ms.
    func peak() -> Float { render(4_800) }
    var loudest: Float { state.withLock { $0.loudest } }
    /// Not while a piece is being rendered, which would be counted afterwards.
    func forgetSounds() { rendering.withLock { _ in state.withLock { $0.loudest = 0 } } }
    var isOff: Bool { state.withLock { $0.render == nil && !$0.isActive } }
}

/// Runs a call on a thread of its own, so that a busy Mac can't delay it. As in the acceptance tests.
final class CallThread: TaskExecutor {
    private let queue = DispatchQueue(label: "test.call-thread")

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }

    /// Makes the call, and doesn't wait for anything.
    static func begin<Value: Sendable>(
        _ body: @escaping @Sendable () async -> Value
    ) -> Task<Value, Never> {
        Task(executorPreference: CallThread()) { await body() }
    }

    /// Makes the call, and returns once it waits for something.
    static func call<Value: Sendable>(
        _ body: @escaping @Sendable () async -> Value
    ) -> Task<Value, Never> {
        let thread = CallThread()
        let task = Task(executorPreference: thread) { await body() }
        thread.queue.sync {}
        return task
    }
}

/// The call ends within `rule` seconds. A busy machine may wake everybody late: a timer beside the call shows by how
/// much, and only that is allowed on top, up to 1 s. As in the acceptance tests.
func expectEnd(
    within rule: Double, sourceLocation: SourceLocation = #_sourceLocation,
    _ call: () async throws -> Void
) async rethrows {
    let start = ContinuousClock.now
    // About when the module itself gives up.
    let due = start + .seconds(rule - 0.2)
    let timer = CallThread.begin {
        try? await Task.sleep(until: due, clock: .continuous)
        return ContinuousClock.now - due
    }
    defer { timer.cancel() }
    try await call()
    let time = ContinuousClock.now - start
    guard time >= .seconds(rule) else { return }
    let late = min(await timer.value, .seconds(1))
    #expect(
        time < .seconds(rule) + late, "the machine was late by \(late)",
        sourceLocation: sourceLocation)
}

/// Holds a call to the hardware until the test lets it go.
final class Gate: Sendable {
    private let entered = DispatchSemaphore(value: 0)
    private let opened = DispatchSemaphore(value: 0)

    /// Called by the hardware.
    func hold() {
        entered.signal()
        _ = opened.wait(timeout: .now() + 60)
    }

    /// Returns once the hardware is held.
    func isReached() async {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                _ = self.entered.wait(timeout: .now() + 60)
                done.resume()
            }
        }
    }

    func open() { opened.signal() }

    /// Returns once `open` was called. For a gate that holds nothing.
    func isOpened() async {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                _ = self.opened.wait(timeout: .now() + 60)
                done.resume()
            }
        }
    }
}

/// What the owner promises beyond the acceptance tests. One at a time, because many of them measure times.
@Suite(.serialized) struct AudioOwnerTests {
    private let hardware = BenchHardware()
    private let sound = SignatureID(rawValue: "sig-01")
    private static let speaker = AudioOutput(type: "Speaker", id: "speaker")
    private static let otherEarbuds = AudioOutput(
        type: "BluetoothA2DPOutput", id: "other earbuds")
    private static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")

    /// Earbuds that drop while the session starts must not move the loop to the speaker, even if the notice
    /// says nothing. Neither may an output that joins them.
    @Test(arguments: [[speaker], [earbuds, speaker], []] as [Set<AudioOutput>])
    func otherOutputsDuringActivationEndTheStart(new: Set<AudioOutput>) async {
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in
                hardware.state.withLock { $0.outputs = new }
                hardware.send(.outputsMayHaveChanged)
            }
        }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        await #expect(throws: AudioRefusal.cancelled) {
            try await player.start(signature: sound, mode: .alone)
        }
        #expect(hardware.isOff && hardware.loudest == 0)
    }

    /// They go right after the sound was let out, and no notice has come yet.
    @Test func earbudsGoneAtTheLastMomentEndTheStart() async {
        hardware.state.withLock {
            // At the call, after the activation, and before the sound is let out.
            $0.looks = Array(repeating: [Self.earbuds], count: 3)
            $0.outputs = [Self.speaker]
        }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        await #expect(throws: AudioRefusal.cancelled) {
            try await player.start(signature: sound, mode: .alone)
        }
        #expect(hardware.isOff)
    }

    @Test func anEngineThatNeverAsksEndsTheStart() async {
        hardware.state.withLock { $0.isStalled = true }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let began = ContinuousClock.now
        await #expect(throws: AudioRefusal.silentEngine) {
            try await player.start(signature: sound, mode: .alone)
        }
        #expect(ContinuousClock.now - began < .seconds(3.5))
        #expect(hardware.isOff)
    }

    /// Whether the start succeeded.
    private func start(_ player: StudyLoop) async -> Bool {
        (try? await player.start(signature: sound, mode: .overMusic)) != nil
    }

    /// iOS uses other outputs from now on.
    private func move(to output: AudioOutput, notice: Bool = true) {
        hardware.state.withLock { $0.outputs = [output] }
        if notice { hardware.send(.outputsMayHaveChanged) }
    }

    /// A call that begins before there is a sound to silence.
    @Test func aCallDuringActivationStopsTheStart() async {
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in hardware.send(.interruptionBegan) }
        }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        await #expect(throws: AudioRefusal.cancelled) {
            try await player.start(signature: sound, mode: .alone)
        }
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
    }

    /// The engine's start hangs. A stop, or a check that begins, must not wait for it to be silent.
    @Test(arguments: [true, false]) func aStopSilencesDuringASlowStart(claims: Bool) async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        let gate = Gate()
        hardware.state.withLock { $0.duringPlay = { gate.hold() } }
        let starting = CallThread.call { await start(player) }
        await gate.isReached()
        let stop = CallThread.call {
            if claims { _ = try? await owner.claim(.night) } else { await player.stop() }
        }
        // Though nothing else can happen until the start is let go.
        #expect(hardware.peak() == 0)
        #expect(hardware.state.withLock { $0.render != nil }, "the start still hangs")
        gate.open()
        #expect(await !starting.value)
        await stop.value
        #expect(hardware.loudest == 0)
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
    }

    @Test func anUnknownSoundInPlaceOfALoopLeavesTheSessionInactive() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        try await player.start(signature: sound, mode: .alone)
        await #expect(throws: AudioRefusal.unknownSound) {
            try await player.start(signature: SignatureID(rawValue: "sig-99"), mode: .alone)
        }
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
    }

    @Test func onlyOneCheckOrNightAtATime() async throws {
        let owner = AudioOwner(hardware: hardware)
        await #expect(throws: AudioRefusal.inUse) { _ = try await owner.claim(.study) }
        let check = try await owner.claim(.hearingCheck)
        for use in [AudioUse.hearingCheck, .night] {
            await #expect(throws: AudioRefusal.inUse) { _ = try await owner.claim(use) }
        }
        await owner.release(check)
        _ = try await owner.claim(.night)
    }

    /// Nobody could stop the loop any more.
    @Test func aLoopEndsWithItsOwner() async throws {
        var player: StudyLoop? = StudyLoop(owner: AudioOwner(hardware: hardware))
        try await player?.start(signature: sound, mode: .overMusic)
        #expect(hardware.peak() > 0)
        player = nil
        for _ in 0..<200 where hardware.state.withLock({ $0.isActive }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
    }

    /// Other earbuds end a slow start, and the next one is called with them in. The clean-up
    /// after the first comes last, and must not end the next loop.
    @Test func aLossDoesNotEndTheNextLoop() async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        let oldClaim = try await owner.claim(.hearingCheck)
        await owner.release(oldClaim)
        let gate = Gate()
        hardware.state.withLock { $0.duringPlay = { gate.hold() } }
        let first = CallThread.call { await start(player) }
        await gate.isReached()
        hardware.state.withLock { $0.duringPlay = nil }
        move(to: Self.otherEarbuds)
        // Lost for the first, and there at the call of the second.
        let second = CallThread.call { await start(player) }
        gate.open()
        #expect(await !first.value)
        #expect(await second.value)
        // An old claim changes nothing, but takes its turn after the clean-up.
        await owner.release(oldClaim)
        #expect(hardware.peak() > 0)
    }

    /// Gone and back again while a start waits: still a loss from its call on.
    @Test func earbudsThatDropForAMomentStopAWaitingStart() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        move(to: Self.earbuds)
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let first = CallThread.call { await start(player) }
        await gate.isReached()
        hardware.state.withLock { $0.duringActivation = nil }
        let second = CallThread.call { await start(player) }
        move(to: Self.speaker)
        move(to: Self.earbuds)
        gate.open()
        #expect(await !first.value)
        #expect(await !second.value)
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
        // The next call starts afresh.
        #expect(await start(player))
        #expect(hardware.peak() > 0)
    }

    /// Nothing sounds yet, but a start is on its way to the earbuds when they go without a notice. The next
    /// one must not take the speaker instead.
    @Test func earbudsLostUnderAWaitingStartStopTheNextOne() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        move(to: Self.earbuds)
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let first = CallThread.call { await start(player) }
        await gate.isReached()
        hardware.state.withLock { $0.duringActivation = nil }
        move(to: Self.speaker, notice: false)
        let second = CallThread.call { await start(player) }
        gate.open()
        #expect(await !first.value)
        #expect(await !second.value)
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
        #expect(hardware.loudest == 0)
    }

    // MARK: The wait for headphones

    private func soundsAfterWait(_ player: StudyLoop) -> Task<Bool, Never> {
        move(to: Self.speaker)
        return CallThread.call { await start(player) }
    }

    @Test func theTwoTimesOfTheWait() {
        #expect(AudioOwner.headphoneWait == 3)
        #expect(AudioOwner.steadyTime == 0.5)
    }

    /// Without the wait's own limit nothing would end it.
    @Test func withoutHeadphonesItGivesUpAfter3Seconds() async throws {
        move(to: Self.speaker)
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let began = ContinuousClock.now
        await #expect(throws: AudioRefusal.noHeadphones) {
            try await player.start(signature: sound, mode: .overMusic)
        }
        let time = ContinuousClock.now - began
        #expect(time > .seconds(2.9) && time < .seconds(5))
        #expect(hardware.state.withLock { $0.plays } == 1, "one engine, in digital silence")
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// Headphones that come need 0.5 s, also without a notice. Those that are there at the call don't.
    @Test func headphonesThatComeMustStayForHalfASecond() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let starting = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(200))
        let came = ContinuousClock.now
        move(to: Self.earbuds, notice: false)
        #expect(await starting.value)
        #expect(ContinuousClock.now - came >= .milliseconds(500))
        #expect(hardware.peak() > 0)
        #expect(await player.isPlaying)
        // From now on they are lost like any others.
        move(to: Self.speaker)
        #expect(await !player.isPlaying)
        _ = hardware.peak()
        #expect(hardware.peak() == 0)
    }

    /// They come, go for a moment, and come back: the half second starts again. Each going is no loss yet.
    @Test func aMomentWithoutThemStartsTheHalfSecondAgain() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let starting = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(100))
        var last = ContinuousClock.now
        for _ in 0..<4 {
            move(to: Self.speaker)
            last = .now
            move(to: Self.earbuds)
            try await Task.sleep(for: .milliseconds(300))
        }
        #expect(await starting.value)
        #expect(ContinuousClock.now - last >= .milliseconds(500))
        #expect(hardware.peak() > 0)
    }

    /// The new engine has the new rate, and gets half a second too: iOS may halt it again.
    @Test func anEngineThatHaltsDuringTheWaitGetsASuccessor() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let starting = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(100))
        move(to: Self.earbuds)
        try await Task.sleep(for: .milliseconds(300))
        hardware.state.withLock { $0.rate = 24_000 }
        let halted = ContinuousClock.now
        hardware.reportHalt()
        #expect(await starting.value)
        #expect(ContinuousClock.now - halted >= .milliseconds(500))
        #expect(hardware.state.withLock { $0.plays } == 2)
        #expect(hardware.state.withLock { $0.activations } == 2, "which gives the new rate")
        #expect(hardware.state.withLock { !$0.hadTwoEngines })
        #expect(try isPlayed(atRate: 24_000))
        #expect(try !isPlayed(atRate: 48_000))
        // Once it sounds, a halt is a loss.
        hardware.reportHalt()
        #expect(await !player.isPlaying)
        _ = hardware.peak()
        #expect(hardware.peak() == 0)
    }

    /// Whether the sound that was made for this rate plays, at the level over music.
    private func isPlayed(atRate rate: Double) throws -> Bool {
        let made = try #require(SignatureCatalog.samples(for: sound, sampleRate: rate))
        let gain = Levels.gain(of: StudyLoop.levelOverMusic)
        // After the soft start, and not in one of the short silences.
        _ = hardware.samples(4_800)
        var piece: [Float] = []
        for _ in 0..<100 where (piece.map(abs).max() ?? 0) < 0.01 { piece = hardware.samples(200) }
        return made.indices.dropLast(200).contains { start in
            piece.indices.allSatisfy { abs(made[start + $0] * gain - piece[$0]) < 1e-5 }
        }
    }

    /// While iOS changes the outputs an engine may not start. Without a wait that ends the start.
    @Test func anEngineThatFailsDuringTheWaitGetsASuccessor() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock { $0.failingPlays = 1 }
        #expect(await !start(player))
        hardware.state.withLock { $0.failingPlays = 2 }
        let starting = soundsAfterWait(player)
        move(to: Self.earbuds)
        #expect(await starting.value)
        #expect(hardware.peak() > 0)
    }

    /// The same with the session, for example while there is no output at all.
    @Test func aFailedActivationDuringTheWaitIsTriedAgain() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock { $0.failingActivations = 1 }
        #expect(await !start(player), "with headphones there is no wait")
        hardware.state.withLock { $0.failingActivations = 2 }
        let starting = soundsAfterWait(player)
        move(to: Self.earbuds)
        #expect(await starting.value)
        #expect(hardware.peak() > 0)
    }

    /// If it never succeeds, that isn't tried for longer than the wait.
    @Test func activationsThatAlwaysFailEndWithTheWait() async {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock { $0.failingActivations = .max }
        let starting = soundsAfterWait(player)
        move(to: Self.earbuds)
        let began = ContinuousClock.now
        #expect(await !starting.value)
        #expect(ContinuousClock.now - began < .seconds(4))
        #expect(hardware.isOff && hardware.loudest == 0)
    }

    /// A stop is called while the start waits, and headphones come at the same moment.
    @Test func aStopEndsTheWaitBeforeItReturns() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let starting = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(100))
        let began = ContinuousClock.now
        await player.stop()
        #expect(ContinuousClock.now - began < .seconds(1))
        #expect(hardware.isOff)
        #expect(await !starting.value)
        move(to: Self.earbuds)
        #expect(await start(player), "a later start isn't affected")
    }

    /// It waits, and its headphones are not there. The next start has them, and is lost only with them.
    @Test func headphonesOfTheNextStartCountOnlyForThatOne() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let first = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(100))
        move(to: Self.earbuds)
        // Not steady yet, so the first still waits.
        let second = CallThread.call { await start(player) }
        #expect(await !first.value)
        #expect(await second.value)
        #expect(hardware.peak() > 0)
    }

    /// While a newer start is on its way, the old loop doesn't count any more.
    @Test func isPlayingIsFalseWhileOneLoopReplacesAnother() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        #expect(await player.isPlaying)
        let gate = Gate()
        hardware.state.withLock { $0.duringPlay = { gate.hold() } }
        let next = CallThread.call { await start(player) }
        #expect(await !player.isPlaying)
        await gate.isReached()
        #expect(await !player.isPlaying)
        gate.open()
        #expect(await next.value)
        #expect(await player.isPlaying)
    }

    /// When the first engine was halted.
    private func firstHalt() async throws -> ContinuousClock.Instant {
        for _ in 0..<500 where hardware.state.withLock({ $0.halts.isEmpty }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        return try #require(hardware.state.withLock { $0.halts.first })
    }

    /// The engine is gone, so nothing would ever render the fade.
    @Test func aHaltedEngineIsNotWaitedFor() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        #expect(hardware.peak() > 0)
        let began = ContinuousClock.now
        hardware.reportHalt()
        #expect(try await firstHalt() - began < .milliseconds(90))
    }

    /// Not even a fade may reach other people. The engine asks only when the test does, so nothing is missed.
    @Test(arguments: [[speaker], [earbuds, speaker], []] as [Set<AudioOutput>])
    func withoutHeadphonesTheFirstSampleIsSilent(new: Set<AudioOutput>) async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        try await player.start(signature: sound, mode: .overMusic)
        hardware.state.withLock { $0.isStalled = true }
        #expect(hardware.peak() > 0)
        hardware.state.withLock { $0.outputs = new }
        hardware.send(.outputsMayHaveChanged)
        #expect(hardware.samples(4_800).allSatisfy { $0 == 0 })
    }

    /// In headphones nobody else hears it, and a sudden end would click.
    @Test func inOtherHeadphonesALossFades() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        // The clean-up halts the engine after 100 ms, so on a very busy Mac the look may come too late.
        for _ in 0..<20 {
            move(to: Self.earbuds)
            hardware.state.withLock { $0.isStalled = false }
            try await player.start(signature: sound, mode: .overMusic)
            hardware.state.withLock { $0.isStalled = true }
            // Not in one of the short silences of the sound.
            for _ in 0..<1_000 where (hardware.samples(96).map(abs).min() ?? 0) == 0 {}
            let engine = hardware.engine
            move(to: Self.otherEarbuds)
            let rest = hardware.samples(4_800)
            guard !rest.isEmpty, hardware.engine == engine else { continue }
            #expect(rest.prefix(96).contains { $0 != 0 })
            #expect(rest.dropFirst(481).allSatisfy { $0 == 0 })
            return
        }
        Issue.record("never looked in time")
    }

    /// The gate is open, but the start hasn't returned.
    @Test func aLossBeforeTheStartReturnsIsSilentAtOnce() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock { $0.isStalled = true }
        let starting = CallThread.call { await start(player) }
        // It returns once the engine has come back after a piece that isn't silent, and this is the first.
        for _ in 0..<200 where hardware.loudest == 0 {
            try await Task.sleep(for: .milliseconds(2))
            _ = hardware.samples(1_500)
        }
        #expect(hardware.loudest > 0)
        move(to: Self.speaker)
        #expect(hardware.samples(4_800).allSatisfy { $0 == 0 })
        #expect(await !starting.value)
        #expect(hardware.isOff)
    }

    /// A stop fades out, and the earbuds go before that is over.
    @Test func aFadeDoesNotMoveToTheSpeaker() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        try await player.start(signature: sound, mode: .overMusic)
        hardware.state.withLock { $0.isStalled = true }
        let stopping = CallThread.call { await player.stop() }
        move(to: Self.speaker)
        #expect(hardware.samples(4_800).allSatisfy { $0 == 0 })
        await stopping.value
        #expect(hardware.isOff)
    }

    /// There is no fade to wait for, though the engine still runs.
    @Test func theEndDoesNotWaitWithoutHeadphones() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.isStalled = true }
        let began = ContinuousClock.now
        move(to: Self.speaker)
        #expect(try await firstHalt() - began < .milliseconds(90))
    }

    /// The start is called after the claim, but has its turn first. With and without headphones.
    @Test(arguments: [earbuds, speaker])
    func aStartThatSlipsInBeforeAClaimGivesWay(output: AudioOutput) async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        move(to: output)
        owner.announceClaim()
        let starting = CallThread.call { await start(player) }
        let began = ContinuousClock.now
        let claim = try await owner.takeAnnouncedClaim(.night)
        #expect(ContinuousClock.now - began < .seconds(1.5), "not the 3 s of the wait")
        #expect(await !starting.value)
        #expect(hardware.loudest == 0 && hardware.isOff)
        // Afterwards starts are possible again.
        await owner.release(claim)
        move(to: Self.earbuds)
        #expect(await start(player))
    }

    /// The same if it waits for headphones already when the claim is called.
    @Test func aStartThatWaitsGivesWayToAClaim() async throws {
        let owner = AudioOwner(hardware: hardware)
        let starting = soundsAfterWait(StudyLoop(owner: owner))
        try await Task.sleep(for: .milliseconds(100))
        let began = ContinuousClock.now
        _ = try await owner.claim(.hearingCheck)
        #expect(ContinuousClock.now - began < .seconds(1.5))
        #expect(await !starting.value)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// The next loop has no engine yet, so the old number is still the last one that was given.
    @Test func aLateHaltDuringTheNextActivationChangesNothing() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        let old = hardware.engine
        await player.stop()
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in hardware.send(.engineHalted(old)) }
        }
        #expect(await start(player))
        #expect(hardware.engine != old)
        #expect(await player.isPlaying)
    }

    /// The wait goes on with the engine it has.
    @Test func aLateHaltDuringTheWaitChangesNothing() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        let old = hardware.engine
        await player.stop()
        let starting = soundsAfterWait(player)
        try await Task.sleep(for: .milliseconds(300))
        hardware.send(.engineHalted(old))
        move(to: Self.earbuds)
        #expect(await starting.value)
        #expect(hardware.state.withLock { $0.plays } == 2, "one for each start")
    }

    /// The first start waits and is over with the call of the second, but holds the queue. Its engine is the
    /// newest there is.
    @Test func aHaltUnderAnOutdatedStartIsNoLossForTheNext() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let gate = Gate()
        hardware.state.withLock { $0.duringPlay = { gate.hold() } }
        let first = soundsAfterWait(player)
        await gate.isReached()
        hardware.state.withLock { $0.duringPlay = nil }
        move(to: Self.earbuds)
        let second = CallThread.call { await start(player) }
        hardware.reportHalt()
        gate.open()
        #expect(await !first.value)
        #expect(await second.value)
        #expect(await player.isPlaying)
    }

    /// The older start is held up on its way to the queue, and gets there after the later one.
    @Test func theLatestStartWins() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let older = Task.detached { [self] in await start(player) }
        await gate.isReached()
        #expect(await start(player))
        let engine = hardware.engine
        gate.open()
        #expect(await !older.value)
        #expect(hardware.engine == engine, "nothing was started after it")
        #expect(await player.isPlaying)
        #expect(hardware.peak() > 0)
    }

    /// A notice reads the outputs, and is held up while earbuds come and a loop starts in them.
    @Test func anOldReadingDoesNotEndTheLoop() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let gate = Gate()
        hardware.state.withLock {
            $0.outputs = [Self.speaker]
            $0.duringLook = { gate.hold() }
        }
        let notice = Task.detached { [hardware] in hardware.send(.outputsMayHaveChanged) }
        await gate.isReached()
        move(to: Self.earbuds)
        #expect(await start(player))
        gate.open()
        await notice.value
        #expect(await player.isPlaying)
        #expect(hardware.peak() > 0)
    }

    /// The start still finds the earbuds, but a notice has seen since that they are gone.
    @Test func anOldReadingDoesNotHideALoss() async {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let starting = Task.detached { [self] in await start(player) }
        await gate.isReached()
        move(to: Self.speaker)
        gate.open()
        #expect(await !starting.value)
        #expect(hardware.state.withLock { $0.activations } == 0, "it ends at once")
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// Whoever cancelled it doesn't give it back.
    @Test func aCancelledClaimIsGivenBack() async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        owner.announceClaim()
        let claiming = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await owner.takeAnnouncedClaim(.night)
        }
        await #expect(throws: CancellationError.self) { try await claiming.value }
        #expect(await start(player))
    }

    /// Nothing was asked for, so the loop goes on.
    @Test func aClaimCancelledBeforeItsCallChangesNothing() async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        #expect(await start(player))
        let claiming = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await owner.claim(.night)
        }
        await #expect(throws: CancellationError.self) { try await claiming.value }
        #expect(await player.isPlaying)
    }

    @Test func theAgeOfARequestCannotCrash() {
        let second: UInt64 = 1_000_000_000
        #expect(SoundGate.isRecent(second, at: second + second / 2, within: 0.5))
        #expect(!SoundGate.isRecent(second, at: 2 * second, within: 0.5))
        #expect(!SoundGate.isRecent(0, at: 0, within: 0.5), "never asked")
        #expect(!SoundGate.isRecent(0, at: .max, within: 0.5))
        #expect(SoundGate.isRecent(second + 1, at: second, within: 0.5))
        #expect(SoundGate.isRecent(.max, at: 0, within: 0.5))
        #expect(!SoundGate.isRecent(1, at: .max, within: 0.5))
    }

    // MARK: Other headphones

    /// Whether the loop plays again within 4 s, and when. The owner's own limit is 2 s.
    private func returnOf(_ player: StudyLoop) async throws -> ContinuousClock.Instant? {
        let began = ContinuousClock.now
        while ContinuousClock.now - began < .seconds(4) {
            if await player.isPlaying { return .now }
            try await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    /// From here on `loudest` counts anew.
    private func forgetSounds() { hardware.forgetSounds() }

    @Test func theTimeOfAMove() { #expect(AudioOwner.longestMove == 2) }

    /// Half a second without a break, and at the rate of the new ones.
    @Test func otherHeadphonesMustStayForHalfASecond() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.rate = 24_000 }
        move(to: Self.otherEarbuds)
        try await Task.sleep(for: .milliseconds(300))
        move(to: Self.speaker)
        forgetSounds()
        try await Task.sleep(for: .milliseconds(100))
        #expect(hardware.loudest == 0)
        let last = ContinuousClock.now
        move(to: Self.otherEarbuds)
        let back = try #require(try await returnOf(player))
        #expect(back - last >= .milliseconds(500))
        #expect(try isPlayed(atRate: 24_000))
        #expect(hardware.state.withLock { !$0.hadTwoEngines })
    }

    private static let wired = AudioOutput(type: "Headphones", id: "wired")
    private static let usb = AudioOutput(type: "USBAudio", id: "usb")

    /// Where it doesn't go: see the acceptance tests.
    @Test(arguments: [
        (earbuds, wired), (usb, wired), (wired, AudioOutput(type: "Headphones", id: "other wired")),
        (usb, AudioOutput(type: "USBAudio", id: "other usb")),
        (earbuds, AudioOutput(type: "BluetoothLE", id: "other earbuds")),
    ])
    func theLoopMovesToWiredOnesAndToTheSameKind(old: AudioOutput, new: AudioOutput) async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        move(to: old)
        #expect(await start(player))
        move(to: new)
        #expect(try await returnOf(player) != nil)
    }

    /// The gate is open, but the engine hasn't come back for the next piece. Now the loop has 2 s again, and the
    /// first earbuds are others than the ones it is lost in.
    @Test(arguments: [false, true]) func aLossAsItComesBackIsANewMove(halts: Bool) async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.isStalled = true }
        move(to: Self.otherEarbuds)
        for _ in 0..<500 where hardware.state.withLock({ $0.plays }) < 2 {
            try await Task.sleep(for: .milliseconds(5))
        }
        forgetSounds()
        for _ in 0..<500 where hardware.loudest == 0 {
            try await Task.sleep(for: .milliseconds(5))
            _ = hardware.samples(480)
        }
        #expect(hardware.loudest > 0, "it was let out")
        if halts { hardware.reportHalt() }
        move(to: Self.earbuds)
        hardware.state.withLock { $0.isStalled = false }
        #expect(await !player.isPlaying)
        #expect(try await returnOf(player) != nil)
        #expect(hardware.state.withLock { !$0.hadTwoEngines })
    }

    /// It was let out in the last moments of its first move. The second one isn't cut short by that.
    @Test func aLossAfterALateReturnHasItsOwnTime() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.isStalled = true }
        let firstLoss = ContinuousClock.now
        move(to: Self.speaker)
        forgetSounds()
        try await Task.sleep(for: .milliseconds(900))
        move(to: Self.otherEarbuds)
        for _ in 0..<500 where hardware.loudest == 0 {
            try await Task.sleep(for: .milliseconds(5))
            _ = hardware.samples(480)
        }
        #expect(hardware.loudest > 0, "it was let out")
        #expect(ContinuousClock.now - firstLoss > .milliseconds(1_300))
        move(to: Self.speaker)
        forgetSounds()
        hardware.state.withLock { $0.isStalled = false }
        try await Task.sleep(for: .milliseconds(800))
        #expect(hardware.loudest == 0)
        move(to: Self.earbuds)
        let back = try #require(try await returnOf(player))
        #expect(back - firstLoss > .seconds(2), "later than the first move could last")
    }

    enum NoMove: CaseIterable { case sameOnesBack, haltOnly, otherType, otherOnesJoin }

    /// None of these is a move to other headphones.
    @Test(arguments: NoMove.allCases) func onlyOtherHeadphonesBringItBack(what: NoMove) async throws
    {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        switch what {
        case .sameOnesBack:
            move(to: Self.speaker)
            move(to: Self.earbuds)
        case .haltOnly: hardware.reportHalt()
        case .otherType: move(to: AudioOutput(type: "BluetoothLE", id: Self.earbuds.id))
        case .otherOnesJoin:
            hardware.state.withLock { $0.outputs = [Self.earbuds, Self.otherEarbuds] }
            hardware.send(.outputsMayHaveChanged)
        }
        // Until then the fade may still be heard.
        _ = try await firstHalt()
        forgetSounds()
        #expect(try await returnOf(player) == nil)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// They come in time, but couldn't stay for half a second within the 2 s.
    @Test func otherHeadphonesAtTheEndOfTheTimeGetNothing() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        move(to: Self.speaker)
        forgetSounds()
        try await Task.sleep(for: .milliseconds(1_700))
        move(to: Self.otherEarbuds)
        #expect(try await returnOf(player) == nil)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    @Test func theLoopCanMoveMoreThanOnce() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        move(to: Self.otherEarbuds)
        #expect(try await returnOf(player) != nil)
        move(to: Self.earbuds)
        #expect(await !player.isPlaying)
        #expect(try await returnOf(player) != nil)
        // Without an active session, iOS may suspend the app on a locked phone.
        #expect(hardware.state.withLock { $0.deactivations } == 0)
        await player.stop()
        #expect(hardware.isOff)
    }

    /// Nothing may come late, when nobody expects it any more.
    @Test func aSilentEngineEndsTheMoveInTime() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.isStalled = true }
        move(to: Self.speaker)
        try await Task.sleep(for: .milliseconds(1_000))
        move(to: Self.otherEarbuds)
        try await Task.sleep(for: .milliseconds(1_500))
        #expect(hardware.isOff)
        #expect(await !player.isPlaying)
    }

    /// The stop comes between the loss and the clean-up, which finds nothing to go on with.
    @Test func aStopRightAfterTheLossIsForGood() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock { $0.isStalled = true }
        // Held up in the fade, which nobody renders.
        move(to: Self.otherEarbuds)
        await player.stop()
        #expect(hardware.isOff)
        hardware.state.withLock { $0.isStalled = false }
        forgetSounds()
        #expect(try await returnOf(player) == nil)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// The move has begun, but its new engine is still to come.
    @Test func aCallWhileTheOldEngineEndsIsForGood() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        hardware.state.withLock {
            $0.duringHalt = { [hardware] in hardware.send(.interruptionBegan) }
        }
        move(to: Self.otherEarbuds)
        #expect(try await returnOf(player) == nil)
        #expect(hardware.isOff)
        #expect(hardware.state.withLock { $0.plays } == 1)
    }

    // MARK: Order and cancelling

    /// "If this throws, nothing is playing" holds for the latest call, whichever has its turn last.
    @Test func anOlderStartDoesNotFollowOneThatFailed() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let older = Task.detached { [self] in await start(player) }
        await gate.isReached()
        await #expect(throws: AudioRefusal.unknownSound) {
            try await player.start(signature: SignatureID(rawValue: "sig-99"), mode: .alone)
        }
        gate.open()
        #expect(await !older.value)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// Both wait behind a slow start. The second must not find the audio taken by the first.
    @Test func aClaimCancelledBeforeItsTurnNeverHasTheAudio() async throws {
        let owner = AudioOwner(hardware: hardware)
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let starting = CallThread.call { await start(StudyLoop(owner: owner)) }
        await gate.isReached()
        let first = CallThread.call { (try? await owner.claim(.hearingCheck)) != nil }
        first.cancel()
        let second = CallThread.call { (try? await owner.claim(.night)) != nil }
        gate.open()
        #expect(await !first.value)
        #expect(await second.value)
        #expect(await !starting.value)
    }

    /// Its call has silenced the loop, and nobody else would ever switch off the engine.
    @Test func aCancelledClaimLeavesNoEngineBehind() async throws {
        let owner = AudioOwner(hardware: hardware)
        #expect(await start(StudyLoop(owner: owner)))
        owner.announceClaim()
        let claiming = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await owner.takeAnnouncedClaim(.night)
        }
        await #expect(throws: CancellationError.self) { try await claiming.value }
        #expect(hardware.isOff)
    }

    /// The loop before it must end too: after a start that throws, nothing plays.
    @Test func aStartCancelledFromTheBeginningEndsTheOldLoop() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        #expect(await start(player))
        let next = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await player.start(signature: sound, mode: .overMusic)
        }
        await #expect(throws: CancellationError.self) { try await next.value }
        #expect(hardware.isOff)
        #expect(hardware.state.withLock { $0.plays } == 1)
        #expect(await start(player), "a later start isn't affected")
    }

    /// The sound is already let out when the task ends.
    @Test func aStartCancelledWhileItBeginsIsSilentAtOnce() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock { $0.isStalled = true }
        let starting = CallThread.call { await start(player) }
        for _ in 0..<200 where hardware.loudest == 0 {
            try await Task.sleep(for: .milliseconds(2))
            _ = hardware.samples(1_500)
        }
        #expect(hardware.loudest > 0)
        starting.cancel()
        // Only the fade.
        #expect(hardware.samples(4_800).dropFirst(481).allSatisfy { $0 == 0 })
        #expect(await !starting.value)
        #expect(hardware.isOff)
    }

    /// Whoever got the loop may be done long before it.
    @Test func theLoopOutlivesTheTaskOfItsStart() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let starting = CallThread.call { await start(player) }
        #expect(await starting.value)
        starting.cancel()
        #expect(await player.isPlaying)
        #expect(hardware.peak() > 0)
    }

    /// A stop that comes first belongs to what was called before it.
    @Test func aStopDoesNotCancelALaterStart() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        for _ in 0..<3 {
            await player.stop()
            try await player.start(signature: sound, mode: .alone)
            #expect(hardware.peak() > 0)
        }
    }
}
