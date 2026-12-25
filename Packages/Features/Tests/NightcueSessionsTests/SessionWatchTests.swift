import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

@testable import NightcueSessions

private struct Refused: Error {}
private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let math = Subject(
    id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
    schedule: [])

/// A sleep that lasts until it is woken.
private actor Sleep {
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func sleep() async { await withCheckedContinuation { waiting.append($0) } }
    func wake() {
        for one in waiting { one.resume() }
        waiting = []
    }
    /// Waits until exactly this many sleep, and still do after a moment.
    func until(_ count: Int) async throws {
        repeat {
            while waiting.count != count { try await Task.sleep(for: .milliseconds(1)) }
            try await Task.sleep(for: .milliseconds(10))
        } while waiting.count != count
    }
}

/// A sleep that throws at once, the first few times.
private actor BadSleep {
    private let sleep: Sleep
    private let failures: Int
    private(set) var calls = 0

    init(_ sleep: Sleep, failures: Int) {
        self.sleep = sleep
        self.failures = failures
    }
    func sleep() async throws {
        calls += 1
        if calls <= failures { throw Refused() }
        await sleep.sleep()
    }
}

/// Refuses to give a subject to a session, once.
private actor NoAssigning: StudySessionStore {
    private let store: FakeStudySessionStore
    private var isRefusing = true

    init(_ store: FakeStudySessionStore) { self.store = store }
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await store.begin(app: app, mode: mode, at: time)
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        try await store.finish(id, at: time, confirmed: confirmed)
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        if isRefusing {
            isRefusing = false
            throw Refused()
        }
        try await store.assign(subject: subject, to: session, confirmed: confirmed)
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        try await store.sessions(from: from, to: to)
    }
    func deleteAll() async throws { try await store.deleteAll() }
}

private struct Rig {
    let sessions = FakeStudySessionStore(sessions: [
        StudySession(
            id: UUID(), app: .googleDocs, subjectID: math.id, subjectConfirmed: true, mode: .alone,
            start: nine - 90_000, end: nine - 89_000, endConfirmed: true)
    ])
    let player = FakeStudySoundPlayer()
    let clock = FakeClock(now: nine)
    let sleep = Sleep()

    func tracker(
        _ store: (any StudySessionStore)? = nil, usesRealSleep: Bool = false,
        badSleep: BadSleep? = nil
    ) -> SessionTracker {
        let zero = ContinuousClock.now
        let stepped: @Sendable (Duration) async throws -> Void = { [sleep] _ in
            if let badSleep { try await badSleep.sleep() } else { await sleep.sleep() }
        }
        return SessionTracker(
            subjects: FakeSubjectStore(subjects: [math]), sessions: store ?? sessions,
            player: player, clock: clock,
            uptime: { [clock] in zero + .seconds(clock.now.timeIntervalSince(nine)) },
            calendar: Calendar(identifier: .gregorian),
            sleep: usesRealSleep ? nil : stepped)
    }
    func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }
    /// Waits for what a check does. Nobody sleeping doesn't say that: it is so from the waking on.
    func untilSilent() async throws {
        while player.playing != nil {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(1))
        }
    }
    func untilEnded() async throws {
        while try await today().contains(where: { $0.end == nil }) {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct SessionWatchTests {
    /// The watch may be ending at the very moment of the start. Both orders have to end watched.
    @Test func aStartWhileTheWatchEndsIsWatched() async throws {
        let rig = Rig()
        let tracker = rig.tracker()
        try await tracker.start(app: .googleDocs, mode: .alone)
        for _ in 0..<100 {
            try await rig.sleep.until(1)
            try await tracker.stop(app: nil)
            async let woken: Void = rig.sleep.wake()
            async let started = tracker.start(app: .googleDocs, mode: .alone)
            _ = try await (woken, started)
        }
        try await rig.sleep.until(1)
        rig.clock.advance(by: SessionRules.limit)
        await rig.sleep.wake()
        try await rig.untilSilent()
        try await rig.sleep.until(0)
        #expect(rig.player.playing == nil)
    }

    /// The session it began has to end at its start, though nothing is running.
    @Test func aStartThatFailsIsWatched() async throws {
        let rig = Rig()
        let tracker = rig.tracker(NoAssigning(rig.sessions))
        await #expect(throws: Refused.self) {
            try await tracker.start(app: .googleDocs, mode: .alone)
        }
        #expect(try await rig.today().first?.end == nil)
        try await rig.sleep.until(1)
        await rig.sleep.wake()
        try await rig.untilEnded()
        try await rig.sleep.until(0)
        #expect(try await rig.today().first?.end == nine)
    }

    /// After a new start of the app: no session is running in it, but an answer waits.
    @Test func anAnswerThatWaitsIsWatched() async throws {
        let rig = Rig()
        let old = try await rig.sessions.begin(app: .paper, mode: .alone, at: nine)
        let tracker = rig.tracker()
        rig.sessions.failNext(with: Refused())
        await #expect(throws: Refused.self) {
            try await tracker.confirmEnd(of: old.id, at: nine + 600)
        }
        try await rig.sleep.until(1)
        await rig.sleep.wake()
        try await rig.untilEnded()
        try await rig.sleep.until(0)
        #expect(try await rig.today().first?.end == nine + 600)
        #expect(rig.player.calls.isEmpty)
    }

    /// Without a pause the watch would check without rest, and drain the battery.
    @Test func aSleepThatAlwaysFailsLeavesAPause() async throws {
        let rig = Rig()
        let bad = BadSleep(rig.sleep, failures: .max)
        let tracker = rig.tracker(badSleep: bad)
        try await tracker.start(app: .googleDocs, mode: .alone)
        while await bad.calls == 0 { try await Task.sleep(for: .milliseconds(1)) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(await bad.calls == 1)
        // Still held here, or the watch would have ended with it.
        try await tracker.check()
    }

    @Test func nothingIsWatchedWithoutNeed() async throws {
        let rig = Rig()
        let tracker = rig.tracker()
        try await tracker.check()
        try await tracker.stop(app: nil)
        try await tracker.settle()
        try await rig.sleep.until(0)
    }
}

/// On their own, as each takes 15 seconds: the sleep that the app uses.
@Suite(.timeLimit(.minutes(2))) struct RealSleepTests {
    @Test func theTrackerChecksWithoutHelp() async throws {
        let rig = Rig()
        let tracker = rig.tracker(usesRealSleep: true)
        let began = ContinuousClock.now
        try await tracker.start(app: .googleDocs, mode: .alone)
        rig.clock.advance(by: SessionRules.limit)
        while rig.player.playing != nil { try await Task.sleep(for: .milliseconds(20)) }
        let waited = ContinuousClock.now - began
        #expect(waited >= SessionTracker.checkInterval && waited < .seconds(60))
        // Still held here, or the watch would have ended with it.
        try await tracker.check()
    }

    /// The loop keeps its limit, whatever happens to one sleep, and there is only one watch.
    @Test func aSleepThatFailsEndsNoWatch() async throws {
        let rig = Rig()
        let bad = BadSleep(rig.sleep, failures: 1)
        let tracker = rig.tracker(badSleep: bad)
        let began = ContinuousClock.now
        try await tracker.start(app: .googleDocs, mode: .alone)
        try await rig.sleep.until(1)
        let waited = ContinuousClock.now - began
        #expect(waited >= SessionTracker.checkInterval && waited < .seconds(60))
        #expect(await bad.calls == 2)
        #expect(rig.player.playing != nil)
        rig.clock.advance(by: SessionRules.limit - 1)
        await rig.sleep.wake()
        try await rig.sleep.until(1)
        #expect(rig.player.playing != nil)
        rig.clock.advance(by: 1)
        await rig.sleep.wake()
        try await rig.untilSilent()
        try await rig.sleep.until(0)
        #expect(rig.player.playing == nil)
    }
}
