import Foundation
import NightcueCore
@testable import NightcueNight
import Synchronization
import Testing

// Task 12f: what the acceptance tests don't reach of a player that hangs, on the gate alone.

private struct Failed: Error {}
private let sigA = SignatureID(rawValue: "a")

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
    private let ledger = StudySoundLedger()
    init() { gate = Self.gate(player, ledger) }

    private static func gate(_ player: Player, _ ledger: StudySoundLedger) -> StudySoundGate {
        // No time passes, so that a slow machine can't make the memory late.
        let now = ContinuousClock.now
        return StudySoundGate(
            player: player, ledger: ledger, now: { now }, noNightIsOpen: { true })
    }

    /// Starts this loop, and returns once the player has been asked.
    private func start(
        _ name: String, at other: StudySoundGate? = nil
    ) async throws -> (SignatureID, Task<Void, any Error>) {
        let gate = other ?? gate
        let signature = SignatureID(rawValue: name)
        let task = Task { try await gate.start(signature: signature, mode: .alone) }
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
        let isAgainDone = Mutex(false)
        let again = Task {
            defer { isAgainDone.withLock { $0 = true } }
            return await gate.close()
        }
        while player.stopCount < 2 { try await Task.sleep(for: .milliseconds(1)) }
        try await Task.sleep(for: .milliseconds(20))
        #expect(!isAgainDone.withLock { $0 }, "the start is still unanswered")
        player.answer(first)
        #expect(await closing.value, "it came in time")
        #expect(await again.value)
        await expectRefused(late)
        #expect(player.loop == nil)
    }

    // MARK: Two gates after each other, as before and after "Delete everything" (task 12h)

    /// The new gate starts a loop, and then the old start comes back, and an old tracker stops. The new loop is wanted.
    @Test func anOldGateLeavesTheNewLoopAlone() async throws {
        let (a, old) = try await start("a")
        let closing = Task { await gate.close() }
        while player.stopCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
        let new = Self.gate(player, ledger)
        let (b, loop) = try await start("b", at: new)
        player.answer(b)
        try await loop.value
        let stops = player.stopCount
        player.answer(a)
        await expectRefused(old)
        await gate.stop()
        #expect(await closing.value)
        #expect(player.stopCount == stops)
        // Its own stop still works.
        await new.stop()
        #expect(player.stopCount == stops + 1)
        #expect(player.loop == nil)
    }

    /// The new gate closes for a night, and waits for the start of the old one.
    @Test func aNewGateWaitsForAnOldStart() async throws {
        let (a, old) = try await start("a")
        let first = Task { await gate.close() }
        while player.stopCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
        let new = Self.gate(player, ledger)
        #expect(await !new.close())
        player.answer(a)
        await expectRefused(old)
        #expect(player.loop == nil)
        #expect(await new.close())
        _ = await first.value
    }

    /// The old gate isn't closed, as it should be, and its loop plays. A stop of the new one ends it all the same.
    @Test func aNewGateStopsAnOldLoop() async throws {
        let (a, loop) = try await start("a")
        player.answer(a)
        try await loop.value
        let new = Self.gate(player, ledger)
        await new.stop()
        #expect(player.loop == nil)
        // Also one that is still on its way.
        let (b, late) = try await start("b")
        await new.stop()
        player.answer(b)
        await expectRefused(late)
        #expect(player.loop == nil)
    }

    /// The old gate stops its loop while the new gate's start is on its way, and that start fails.
    @Test func anOldLoopIsSilencedIfTheNewStartFails() async throws {
        let (a, loop) = try await start("a")
        player.answer(a)
        try await loop.value
        let (b, failing) = try await start("b", at: Self.gate(player, ledger))
        await gate.stop()
        #expect(player.stopCount == 0, "a stop now could end the new start")
        player.answer(b, fails: true)
        await #expect(throws: Failed.self) { try await failing.value }
        #expect(player.loop == nil)
    }

    /// The time runs out at once, also before the waiter is noted.
    @Test func aWaitAlwaysEnds() async {
        ledger.beginStoppingAll()
        for _ in 1...5_000 {
            let isAnswered = await ledger.waitForAnswers(atMost: .zero)
            #expect(!isAnswered)
        }
        ledger.answered()
        #expect(await ledger.waitForAnswers(atMost: .zero))
    }

    /// An old loop plays, and no night begins beside it.
    @Test func closingStopsTheLoopOfAnyGate() async throws {
        let (a, loop) = try await start("a")
        player.answer(a)
        try await loop.value
        #expect(await Self.gate(player, ledger).close())
        #expect(player.loop == nil)
    }

    /// The memory answers after 5 seconds, or later. In between iOS may have suspended the app.
    @Test(arguments: [5.0, 5.1, 30_000]) func aLateAnswerOfTheMemoryStartsNothing(
        _ seconds: Double
    ) async throws {
        let begin = ContinuousClock.now
        let passed = Mutex(0.0)
        let gate = StudySoundGate(
            player: player, ledger: ledger,
            now: { begin + .seconds(passed.withLock { $0 }) },
            noNightIsOpen: {
                passed.withLock { $0 += seconds }
                return true
            })
        if seconds > 5 {
            let late = Task { try await gate.start(signature: sigA, mode: .alone) }
            await expectRefused(late)
            #expect(!player.isAsked(sigA))
        }
        // The next one doesn't wait any more.
        let (a, loop) = try await start("a", at: gate)
        player.answer(a)
        try await loop.value
        #expect(player.loop == a)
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

    /// `a` was stopped, `b` and `c` hang, `d` plays. `b` comes, `c` fails, and `a` comes back: `d` is still wanted.
    @Test func anOlderLoopThatComesLateDoesNotReplaceTheLatest() async throws {
        let (a, first) = try await start("a")
        await gate.stop()
        let (b, second) = try await start("b")
        let (c, third) = try await start("c")
        let (d, fourth) = try await start("d")
        player.answer(d)
        try await fourth.value
        player.answer(b)
        try await second.value
        player.answer(c, fails: true)
        await #expect(throws: Failed.self) { try await third.value }
        let stops = player.stopCount
        player.answer(a)
        await expectRefused(first)
        #expect(player.stopCount == stops)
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
