import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let minute = 60.0
private let hour = 3_600.0
private struct Refused: Error {}

/// Stands in for the time between two checks: whoever sleeps goes on only when woken.
private actor SteppedSleep {
    private var waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private(set) var asked: [Duration] = []
    var sleepers: Int { waiting.count }

    func sleep(_ time: Duration) async throws {
        asked.append(time)
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting[id] = $0 }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }
    func wake() {
        let all = waiting.values
        waiting = [:]
        for one in all { one.resume() }
    }
    private func cancel(_ id: UUID) {
        waiting.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }
    /// Waits until exactly one sleeps.
    func untilOne() async throws {
        while waiting.count != 1 { try await Task.sleep(for: .milliseconds(2)) }
    }
    /// Waits until nobody sleeps, and gives a watch that goes on the time to sleep again.
    func untilNone() async throws {
        repeat { try await Task.sleep(for: .milliseconds(50)) } while !waiting.isEmpty
    }
}

/// Nobody calls `check()` in these tests: the tracker has to do it itself.
@Suite(.timeLimit(.minutes(5))) struct SessionWatchAcceptanceTests {
    private let nine = Date(timeIntervalSince1970: 1_700_000_000)
    private let math = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])
    private let player = FakeStudySoundPlayer()
    private let sleep = SteppedSleep()
    private let clock: FakeClock
    private let sessions: FakeStudySessionStore

    init() {
        clock = FakeClock(now: nine)
        let old = StudyApp.allCases.map { [nine, math] in
            StudySession(
                id: UUID(), app: $0, subjectID: math.id, subjectConfirmed: true, mode: .alone,
                start: nine - 48 * hour, end: nine - 47 * hour, endConfirmed: true)
        }
        sessions = FakeStudySessionStore(sessions: old)
    }

    private func tracker() -> SessionTracker {
        let zero = ContinuousClock.now
        return SessionTracker(
            subjects: FakeSubjectStore(subjects: [math]), sessions: sessions, player: player,
            clock: clock,
            uptime: { [clock, nine] in
                zero.advanced(by: .seconds(clock.now.timeIntervalSince(nine)))
            },
            calendar: Calendar(identifier: .gregorian),
            sleep: { [sleep] in try await sleep.sleep($0) })
    }
    private func stored() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }

    /// Waits until the store has an end for this app's session. The suite's time limit ends it if not.
    private func untilEnded(_ app: StudyApp) async throws {
        while try await stored().first(where: { $0.app == app })?.end == nil {
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    @Test func aForgottenLoopStopsAfterTwoHours() async throws {
        for app in [StudyApp.googleDocs, .goodNotes, .paper] {
            clock.set(nine)
            let tracker = tracker()
            _ = try await tracker.start(app: app, mode: .alone)
            for _ in 0..<4 {
                #expect(player.playing != nil)
                try await sleep.untilOne()
                clock.advance(by: 30 * minute)
                await sleep.wake()
            }
            // Nothing is left to watch, so nothing sleeps any more.
            try await untilEnded(app)
            #expect(player.playing == nil)
            try await sleep.untilNone()
            let last = try await stored().first { $0.app == app }
            #expect(last?.end != nil && last?.endConfirmed == false)
            #expect(await sleep.asked.allSatisfy { $0 <= .seconds(15) })
        }
    }

    @Test func aWatchedSessionEndsConfirmed() async throws {
        let tracker = tracker()
        _ = try await tracker.start(app: .googleDocs, mode: .alone)
        for _ in 0..<40 {
            try await sleep.untilOne()
            clock.advance(by: 15)
            await sleep.wake()
        }
        try await sleep.untilOne()
        try await tracker.stop(app: .googleDocs)
        let last = try await stored().last
        #expect(last?.end == nine + 10 * minute && last?.endConfirmed == true)
    }

    /// The phone is full when the two hours are over: the end is saved as soon as there is room.
    @Test func theWatchGoesOnUntilTheEndIsSaved() async throws {
        let tracker = tracker()
        _ = try await tracker.start(app: .googleDocs, mode: .alone)
        try await sleep.untilOne()
        clock.advance(by: 2 * hour)
        for _ in 0..<3 {
            sessions.failNext(with: Refused())
            await sleep.wake()
            try await sleep.untilOne()
            #expect(player.playing == nil)
        }
        #expect(try await stored().last?.end == nil)
        await sleep.wake()
        try await untilEnded(.googleDocs)
        try await sleep.untilNone()
    }

    @Test func thereIsOnlyOneWatch() async throws {
        let tracker = tracker()
        for app in [StudyApp.googleDocs, .quizlet, .googleDocs, .paper] {
            _ = try await tracker.start(app: app, mode: .alone)
        }
        try await sleep.untilOne()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await sleep.sleepers == 1)
        try await tracker.stop(app: nil)
        await sleep.wake()
        try await sleep.untilNone()
        _ = try await tracker.start(app: .paper, mode: .alone)
        try await sleep.untilOne()
        try await tracker.settle()
        await sleep.wake()
        try await sleep.untilNone()
    }

    /// Else "delete everything" would find the store in use.
    @Test func theWatchDoesNotHoldTheTracker() async throws {
        weak var gone: SessionTracker?
        func use() async throws {
            let tracker = tracker()
            gone = tracker
            _ = try await tracker.start(app: .googleDocs, mode: .alone)
            try await sleep.untilOne()
        }
        try await use()
        while gone != nil { try await Task.sleep(for: .milliseconds(2)) }
        await sleep.wake()
        try await sleep.untilNone()
    }
}

/// The tracker together with the real store on disk.
@Suite(.timeLimit(.minutes(5))) struct TrackerWithStoreAcceptanceTests {
    private let nine = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func aDayIsKeptAndEverythingCanBeErased() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        let subject = Subject(
            id: UUID(), name: name, signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
            schedule: [])
        let clock = FakeClock(now: nine)
        let zero = ContinuousClock.now
        let player = FakeStudySoundPlayer()
        func tracker(_ stores: NightcueStores) -> SessionTracker {
            SessionTracker(
                subjects: stores.subjects, sessions: stores.sessions, player: player, clock: clock,
                uptime: { [nine] in
                    zero.advanced(by: .seconds(clock.now.timeIntervalSince(nine)))
                },
                calendar: Calendar(identifier: .gregorian))
        }
        func study() async throws -> [UUID] {
            let stores = try await NightcueStores(folder: folder)
            try await stores.subjects.save(subject)
            let tracker = tracker(stores)
            let notes = try await tracker.start(app: .goodNotes, mode: .alone)
            try await tracker.confirm(subject: subject.id, for: notes.id)
            #expect(player.playing == subject.signatureID)
            clock.advance(by: 40 * minute)
            try await tracker.stop(app: .goodNotes)
            clock.advance(by: hour)
            let docs = try await tracker.start(app: .googleDocs, mode: .alone)
            #expect(docs.subjectID == nil)
            return [notes.id, docs.id]
        }
        let ids = try await study()
        await player.stop()  // as when iOS ends the app
        clock.advance(by: 30 * minute)

        func evening() async throws {
            let tracker = try await tracker(NightcueStores(folder: folder))
            try await tracker.settle()
            let day = try await tracker.overview(from: nine, to: nine + 24 * hour)
            #expect(day.usable.map(\.id) == [ids[0]] && day.needsEnd.map(\.id) == [ids[1]])
            #expect(day.usable.first?.subjectID == subject.id && day.running == nil)
            try await tracker.confirmEnd(of: ids[1], at: nine + 2 * hour)
            let after = try await tracker.overview(from: nine, to: nine + 24 * hour)
            #expect(after.usable.map(\.id) == ids && after.needsEnd.isEmpty)
        }
        try await evening()
        #expect(try !files(holding: name, under: folder).isEmpty)
        try await NightcueStores.erase(folder: folder)
        #expect(try files(holding: name, under: folder).isEmpty)
    }
}
