import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 12e. A start that hangs in the player comes back after other starts and stops. The last word counts: after a stop,
// or a start that failed, no older loop begins.

private let slow = SignatureID(rawValue: "sig-01")
private let quick = SignatureID(rawValue: "sig-02")
private struct NoHeadphones: Error {}

/// Holds every start of `slow` until `letGo()`, and then starts its loop, however late that is.
private final class LatePlayer: StudySoundPlayer {
    private struct State {
        var loop: SignatureID?
        var isHeld = false
        var isLetGo = false
        var quickFails = false
    }
    private let state = Mutex(State())

    var isPlaying: Bool { get async { loop != nil } }
    var loop: SignatureID? { state.withLock { $0.loop } }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        if signature == slow {
            state.withLock { $0.isHeld = true }
            while !state.withLock({ $0.isLetGo }) { try await Task.sleep(for: .milliseconds(1)) }
        } else if state.withLock({ $0.quickFails }) {
            throw NoHeadphones()
        }
        state.withLock { $0.loop = signature }
    }

    func stop() async { state.withLock { $0.loop = nil } }

    func waitUntilHeld() async throws {
        while !state.withLock({ $0.isHeld }) { try await Task.sleep(for: .milliseconds(1)) }
    }
    func letGo() { state.withLock { $0.isLetGo = true } }
    func failQuick() { state.withLock { $0.quickFails = true } }
}

@Suite(.timeLimit(.minutes(1))) struct LateStudyStartTests {
    private let player = LatePlayer()
    private let sound: any StudySoundPlayer
    private let bench: DayBench

    init() throws {
        bench = DayBench(try at("2025-06-10T15:00"), studySound: player)
        sound = bench.coordinator.studySound
    }

    /// Starts `slow`, which hangs, and stops it.
    private func startAndStop() async throws -> Task<Void, any Error> {
        let late = Task { [sound] in try await sound.start(signature: slow, mode: .alone) }
        try await player.waitUntilHeld()
        await sound.stop()
        return late
    }

    @Test func aLateStartIsSilentAfterALaterStartWasStoppedToo() async throws {
        let late = try await startAndStop()
        try await sound.start(signature: quick, mode: .alone)
        #expect(player.loop == quick)
        await sound.stop()
        player.letGo()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await late.value }
        #expect(player.loop == nil)
    }

    @Test func aLateStartIsSilentAfterALaterStartFailed() async throws {
        let late = try await startAndStop()
        player.failQuick()
        await #expect(throws: NoHeadphones.self) {
            try await sound.start(signature: quick, mode: .alone)
        }
        player.letGo()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await late.value }
        #expect(player.loop == nil)
    }

    /// The gate stays usable, and the next start is heard.
    @Test func theNextStartPlays() async throws {
        let late = try await startAndStop()
        player.letGo()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await late.value }
        try await sound.start(signature: quick, mode: .alone)
        #expect(player.loop == quick)
        await sound.stop()
        #expect(player.loop == nil)
    }
}
