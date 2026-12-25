import Foundation
import NightcueCore
@testable import NightcueNight
import Synchronization
import Testing

// Task 12f: what the acceptance tests don't reach of a player that hangs, on the gate alone.

private struct Failed: Error {}

/// Holds each start until the test answers it by its signature, and stops only while it isn't told to hang.
private final class Player: StudySoundPlayer {
    private struct State {
        var loop: SignatureID?
        var starts: [SignatureID: CheckedContinuation<Void, any Error>] = [:]
        var isStopHanging = false
        var stops: [CheckedContinuation<Void, Never>] = []
        var stopCount = 0
    }
    private let state = Mutex(State())

    var loop: SignatureID? { state.withLock { $0.loop } }
    var stopCount: Int { state.withLock { $0.stopCount } }
    var isPlaying: Bool { get async { loop != nil } }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        try await withCheckedThrowingContinuation { answer in
            state.withLock { $0.starts[signature] = answer }
        }
    }

    func stop() async {
        await withCheckedContinuation { answer in
            let isNow = state.withLock {
                $0.stopCount += 1
                if $0.isStopHanging {
                    $0.stops.append(answer)
                    return false
                }
                $0.loop = nil
                return true
            }
            if isNow { answer.resume() }
        }
    }

    func hangOnStop() { state.withLock { $0.isStopHanging = true } }
    func answerStops() {
        let answers = state.withLock {
            $0.isStopHanging = false
            $0.loop = nil
            let answers = $0.stops
            $0.stops = []
            return answers
        }
        for answer in answers { answer.resume() }
    }

    func isAsked(_ signature: SignatureID) -> Bool {
        state.withLock { $0.starts[signature] != nil }
    }
    /// The loop plays. A failure leaves the loop before it on, which is the worst case.
    func answer(_ signature: SignatureID, fails: Bool = false) {
        let answer = state.withLock {
            if !fails { $0.loop = signature }
            return $0.starts.removeValue(forKey: signature)
        }
        if fails { answer?.resume(throwing: Failed()) } else { answer?.resume() }
    }
}

@Suite(.timeLimit(.minutes(1))) struct StudyGateUnitTests {
    private let player = Player()
    private let gate: StudySoundGate
    init() { gate = StudySoundGate(player: player, noNightIsOpen: { true }) }

    /// Starts this loop, and returns once the player has been asked.
    private func start(_ name: String) async throws -> (SignatureID, Task<Void, any Error>) {
        let signature = SignatureID(rawValue: name)
        let task = Task { [gate] in try await gate.start(signature: signature, mode: .alone) }
        while !player.isAsked(signature) { try await Task.sleep(for: .milliseconds(1)) }
        return (signature, task)
    }

    private func expectRefused(_ start: Task<Void, any Error>) async {
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await start.value }
    }

    /// The stop hangs, and no start does.
    @Test func aStopThatHangsIsReportedUntilItIsAnswered() async throws {
        player.hangOnStop()
        let began = ContinuousClock.now
        #expect(await !gate.close())
        #expect(ContinuousClock.now - began >= .seconds(10))
        player.answerStops()
        #expect(await gate.close())
        await gate.open()
        let (first, task) = try await start("a")
        player.answer(first)
        try await task.value
        #expect(player.loop == first)
    }

    /// Whoever closes the gate again waits for the starts of before too.
    @Test func closingAgainStillWaitsForAnOldStart() async throws {
        let (first, late) = try await start("a")
        let closing = Task { await gate.close() }
        while player.stopCount < 1 { try await Task.sleep(for: .milliseconds(1)) }
        let again = Task { await gate.close() }
        while player.stopCount < 2 { try await Task.sleep(for: .milliseconds(1)) }
        try await Task.sleep(for: .milliseconds(20))
        #expect(player.loop == nil)
        player.answer(first)
        #expect(await closing.value, "it came in time")
        #expect(await again.value)
        await expectRefused(late)
        #expect(player.loop == nil)
    }

    /// `a` was stopped, `b` hangs, `c` plays. Then `b` fails, and `a` comes back.
    @Test func aFailureEndsNoLaterLoop() async throws {
        let (a, first) = try await start("a")
        await gate.stop()
        let (b, second) = try await start("b")
        let (c, third) = try await start("c")
        player.answer(c)
        try await third.value
        player.answer(b, fails: true)
        await #expect(throws: Failed.self) { try await second.value }
        let stops = player.stopCount
        player.answer(a)
        await expectRefused(first)
        #expect(player.stopCount == stops, "a later loop is wanted")
    }

    /// `a` was stopped and comes back while `b` and `c` are on their way. Nothing is wanted once both have failed.
    @Test func aRefusedLoopStaysUntilTheLastStartHasFailed() async throws {
        let (a, first) = try await start("a")
        await gate.stop()
        let (b, second) = try await start("b")
        let (c, third) = try await start("c")
        player.answer(a)
        await expectRefused(first)
        let stops = player.stopCount
        player.answer(c, fails: true)
        await #expect(throws: Failed.self) { try await third.value }
        #expect(player.stopCount == stops)
        player.answer(b, fails: true)
        await #expect(throws: Failed.self) { try await second.value }
        #expect(player.loop == nil)
    }

    /// The loop of `a` was replaced by the one of `b`, so a failure after that has nothing to silence.
    @Test func aLaterLoopTakesTheRefusedOnesPlace() async throws {
        let (a, first) = try await start("a")
        await gate.stop()
        let (b, second) = try await start("b")
        player.answer(a)
        await expectRefused(first)
        player.answer(b)
        try await second.value
        let stops = player.stopCount
        let (c, third) = try await start("c")
        player.answer(c, fails: true)
        await #expect(throws: Failed.self) { try await third.value }
        #expect(player.stopCount == stops)
    }
}
