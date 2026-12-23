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
        var halts = 0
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
            $0.halts += 1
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
        let playing = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        hardware.state.withLock {
            $0.duringPlay = {
                playing.signal()
                _ = release.wait(timeout: .now() + 60)
            }
        }
        let start = Task { try? await player.start(signature: sound, mode: .overMusic) }
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                _ = playing.wait(timeout: .now() + 60)
                done.resume()
            }
        }
        #expect(hardware.peak() > 0)
        let stop = Task {
            if claims { _ = try await owner.claim(.night) } else { await player.stop() }
        }
        // Silent soon, though nothing else can happen until the start is let go.
        var peak: Float = 1
        for _ in 0..<1_000 where peak > 0 {
            try await Task.sleep(for: .milliseconds(10))
            peak = hardware.peak()
        }
        #expect(peak == 0)
        #expect(hardware.state.withLock { $0.render != nil }, "the start still hangs")
        release.signal()
        await start.value
        try await stop.value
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
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        let playing = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        hardware.state.withLock {
            $0.duringPlay = {
                playing.signal()
                _ = release.wait(timeout: .now() + 60)
            }
        }
        let first = Task { try await player.start(signature: sound, mode: .overMusic) }
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                _ = playing.wait(timeout: .now() + 60)
                done.resume()
            }
        }
        hardware.state.withLock { $0.duringPlay = nil }
        let second = Task { try await player.start(signature: sound, mode: .overMusic) }
        try await Task.sleep(for: .milliseconds(300))  // until the second one waits
        hardware.state.withLock { $0.outputs = [Self.earbuds] }
        hardware.send(.outputsMayHaveChanged)
        release.signal()
        await #expect(throws: AudioRefusal.cancelled) { try await first.value }
        try await second.value
        try await Task.sleep(for: .milliseconds(300))  // until the clean-up has run
        #expect(hardware.peak() > 0)
    }

    /// Gone and back again before the start had its turn: still a loss from the call of `start` on.
    @Test func earbudsThatDropForAMomentStopAWaitingStart() async throws {
        hardware.state.withLock {
            $0.outputs = [Self.earbuds]
            $0.duringActivation = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.speaker] }
                hardware.send(.outputsMayHaveChanged)
                hardware.state.withLock { $0.outputs = [Self.earbuds] }
                hardware.send(.outputsMayHaveChanged)
            }
        }
        let player = StudyLoop(owner: AudioOwner(hardware: hardware))
        await #expect(throws: AudioRefusal.cancelled) {
            try await player.start(signature: sound, mode: .alone)
        }
        // The next call starts afresh.
        hardware.state.withLock { $0.duringActivation = nil }
        try await player.start(signature: sound, mode: .alone)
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
