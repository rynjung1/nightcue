import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 12f. The study player should answer within 5 seconds, but one that never does must not hold up the app for good.
// No night begins while its loop could still come.

private let slow = SignatureID(rawValue: "sig-01")
private let quick = SignatureID(rawValue: "sig-02")
private struct NoHeadphones: Error {}

/// Holds the starts of each signature in `holding` until they are let go. Then they play, however late that is.
private final class HangingPlayer: StudySoundPlayer {
    private struct State {
        var loop: SignatureID?
        var holding: Set<SignatureID>
        var held: Set<SignatureID> = []
        var quickFails = false
    }
    private let state: Mutex<State>
    init(holding: Set<SignatureID> = [slow]) { state = Mutex(State(holding: holding)) }

    var loop: SignatureID? { state.withLock { $0.loop } }
    var isPlaying: Bool { get async { loop != nil } }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        while state.withLock({
            $0.held.insert(signature)
            return $0.holding.contains(signature)
        }) { try await Task.sleep(for: .milliseconds(1)) }
        // Unlike what the contract asks for, a failure leaves an older loop on: the worst case.
        if signature == quick, state.withLock({ $0.quickFails }) { throw NoHeadphones() }
        state.withLock { $0.loop = signature }
    }

    func stop() async { state.withLock { $0.loop = nil } }

    func waitUntilHeld(_ signature: SignatureID) async throws {
        while !state.withLock({ $0.held.contains(signature) }) {
            try await Task.sleep(for: .milliseconds(1))
        }
    }
    func letGo(_ signature: SignatureID) { _ = state.withLock { $0.holding.remove(signature) } }
    func failQuick() { state.withLock { $0.quickFails = true } }
}

@Suite(.timeLimit(.minutes(2))) struct HangingPlayerTests {
    let afternoon: Date
    init() throws { afternoon = try at("2025-06-10T15:00") }

    @Test func startNightGivesUpAndSaysSo() async throws {
        let player = HangingPlayer()
        let bench = DayBench(afternoon, studySound: player)
        let sound = bench.coordinator.studySound
        let studying = Task { try await sound.start(signature: slow, mode: .alone) }
        try await player.waitUntilHeld(slow)

        let begin = ContinuousClock.now
        await #expect(throws: NightCoordinatorError.studySoundNotStopped) {
            try await bench.coordinator.prepare()
        }
        #expect(ContinuousClock.now - begin >= .seconds(8), "the player may take 5 seconds")
        #expect(ContinuousClock.now - begin < .seconds(40))
        await #expect(throws: (any Error).self) {
            try await bench.coordinator.startNight(noiseLevel: DBFS(value: -60))
        }
        #expect(!bench.engine.isNoisePlaying, "no night while a loop could still come")

        // It comes after all, and is silenced. Then everything works again.
        player.letGo(slow)
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
            try await studying.value
        }
        #expect(player.loop == nil)
        try await bench.coordinator.prepare()
        await bench.coordinator.leave()
        try await sound.start(signature: quick, mode: .alone)
        #expect(player.loop == quick)
        await sound.stop()
    }

    @Test func closingGoesOnAndTheLateLoopIsSilenced() async throws {
        let player = HangingPlayer()
        let bench = DayBench(afternoon, studySound: player)
        let sound = bench.coordinator.studySound
        let studying = Task { try await sound.start(signature: slow, mode: .alone) }
        try await player.waitUntilHeld(slow)
        await bench.coordinator.close()
        player.letGo(slow)
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
            try await studying.value
        }
        #expect(player.loop == nil)
    }

    /// The stopped start comes back while a later one is on its way, and that one then fails.
    @Test func aLateLoopEndsWhenTheLaterStartFails() async throws {
        let player = HangingPlayer(holding: [slow, quick])
        player.failQuick()
        let bench = DayBench(afternoon, studySound: player)
        let sound = bench.coordinator.studySound
        let first = Task { try await sound.start(signature: slow, mode: .alone) }
        try await player.waitUntilHeld(slow)
        await sound.stop()
        let second = Task { try await sound.start(signature: quick, mode: .alone) }
        try await player.waitUntilHeld(quick)
        player.letGo(slow)
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await first.value }
        player.letGo(quick)
        await #expect(throws: NoHeadphones.self) { try await second.value }
        #expect(player.loop == nil)
    }
}
