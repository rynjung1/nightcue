import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// Hardware whose calls a test can hold up or change something in.
private final class BenchHardware: AudioHardware {
    struct State {
        var outputs: Set<AudioOutput> = [AudioOutput(type: "Speaker", id: "speaker")]
        var handler: (@Sendable (AudioNotice) -> Void)?
        var render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?
        var isActive = false
        var haltedAt: ContinuousClock.Instant?
        var duringActivation: (@Sendable () -> Void)?
        var duringPlay: (@Sendable () -> Void)?
    }
    let state = Mutex(State())

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }
    func outputs() -> Set<AudioOutput> { state.withLock { $0.outputs } }
    func activate(_ use: AudioUse) throws -> Double {
        state.withLock { $0.duringActivation }?()
        state.withLock { $0.isActive = true }
        return 48_000
    }
    func play(_ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void) throws {
        state.withLock { $0.render = render }
        state.withLock { $0.duringPlay }?()
    }
    func halt() {
        state.withLock {
            $0.render = nil
            $0.haltedAt = .now
        }
    }
    func deactivate() { state.withLock { $0.isActive = false } }

    func send(_ notice: AudioNotice) { state.withLock { $0.handler }?(notice) }

    /// The loudest sample of the next 100 ms.
    func peak() -> Float {
        guard let render = state.withLock({ $0.render }) else { return 0 }
        var buffer = [Float](repeating: 0.7, count: 4_800)
        buffer.withUnsafeMutableBufferPointer { render($0) }
        return buffer.map(abs).max() ?? 0
    }
}

/// Runs a call on a thread of its own, so that a busy Mac can't delay it. As in the acceptance tests.
private final class CallThread: TaskExecutor {
    private let queue = DispatchQueue(label: "test.call-thread")

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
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

/// Holds a call to the hardware until the test lets it go.
private final class Gate: Sendable {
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
}

/// What the owner promises beyond the acceptance tests.
struct AudioOwnerTests {
    private let hardware = BenchHardware()
    private let sound = SignatureID(rawValue: "sig-01")
    private static let speaker = AudioOutput(type: "Speaker", id: "speaker")
    private static let receiver = AudioOutput(type: "Receiver", id: "receiver")
    private static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")

    /// Earbuds that drop while the session starts must not move the loop to the speaker, even if the
    /// notice says nothing. The phone's own outputs may take turns.
    @Test(arguments: [(earbuds, false), (receiver, true)])
    func outputsMayOnlyChangeInsideThePhoneDuringActivation(old: AudioOutput, starts: Bool) async {
        hardware.state.withLock {
            $0.outputs = [old]
            $0.duringActivation = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.speaker] }
                hardware.send(.outputsMayHaveChanged)
            }
        }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        do {
            try await player.start(signature: sound, mode: .alone)
            #expect(starts)
            #expect(hardware.peak() > 0)
        } catch {
            #expect(!starts)
            #expect(error as? AudioRefusal == .cancelled)
            #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
        }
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
        #expect(hardware.peak() > 0)
        let stop = CallThread.call {
            if claims { _ = try? await owner.claim(.night) } else { await player.stop() }
        }
        // The fade, though nothing else can happen until the start is let go.
        _ = hardware.peak()
        #expect(hardware.peak() == 0)
        #expect(hardware.state.withLock { $0.render != nil }, "the start still hangs")
        gate.open()
        #expect(await !starting.value)
        await stop.value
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

    /// New earbuds hit a slow start while the next one already waits, and may start on them. The clean-up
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
        let second = CallThread.call { await start(player) }
        move(to: Self.earbuds)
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
        #expect(await start(player), "now the speaker is asked for")
    }

    /// Earbuds come and go during the activation, and the notice of their loss is late. It must not find a
    /// loop that is cancelled but still sounds.
    @Test func earbudsThatComeAndGoDuringActivationStopTheStart() async throws {
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.earbuds] }
                hardware.send(.outputsMayHaveChanged)
                hardware.state.withLock { $0.outputs = [Self.speaker] }
            }
        }
        #expect(await !start(player))
        hardware.send(.outputsMayHaveChanged)
        #expect(hardware.state.withLock { $0.render == nil && !$0.isActive })
        hardware.state.withLock { $0.duringActivation = nil }
        #expect(await start(player))
        move(to: Self.earbuds)
        _ = hardware.peak()
        #expect(hardware.peak() == 0)
    }

    /// The engine is gone, so nothing would ever render the fade.
    @Test func aHaltedEngineIsNotWaitedFor() async throws {
        let owner = AudioOwner(hardware: hardware)
        let player = StudyLoop(owner: owner)
        let oldClaim = try await owner.claim(.hearingCheck)
        await owner.release(oldClaim)
        #expect(await start(player))
        #expect(hardware.peak() > 0)
        let began = ContinuousClock.now
        hardware.send(.engineHalted)
        await owner.release(oldClaim)
        let haltedAt = try #require(hardware.state.withLock { $0.haltedAt })
        #expect(haltedAt - began < .milliseconds(90))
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
