import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Synchronization
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

/// A clock that stands still, except for one look: as if iOS had suspended the app right after it, so
/// that a call which came later got its place first.
private final class Looks: Sendable {
    private let zero = ContinuousClock.now
    private let state = Mutex((now: Duration.zero, once: Duration?.none))

    func look() -> ContinuousClock.Instant {
        state.withLock { state in
            defer { state.once = nil }
            return zero + (state.once ?? state.now)
        }
    }
    func set(_ seconds: Double) { state.withLock { $0.now = .seconds(seconds) } }
    /// The next look gives this time, and those after it the present one again.
    func once(_ seconds: Double) { state.withLock { $0.once = .seconds(seconds) } }
}

/// Which came first is what counts, also if they reach the tracker the other way round.
@Suite(.timeLimit(.minutes(5))) struct OrderOfTapsAcceptanceTests {
    private let looks = Looks()
    private let player = FakeStudySoundPlayer()
    private let sessions = FakeStudySessionStore(
        sessions: StudyApp.allCases.map {
            StudySession(
                id: UUID(), app: $0, subjectID: Self.subject.id, subjectConfirmed: true,
                mode: .alone, start: nine - 48 * 3600, end: nine - 47 * 3600, endConfirmed: true)
        })
    private let access: TrackerAccess

    private static let subject = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])

    init() {
        let uptime: @Sendable () -> ContinuousClock.Instant = { [looks] in looks.look() }
        let tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [Self.subject]), sessions: sessions,
            player: player, clock: FakeClock(now: nine), uptime: uptime,
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
        access = TrackerAccess(uptime: uptime) { tracker }
    }

    private func open() async throws -> [StudyApp] {
        try await sessions.sessions(from: nine, to: .distantFuture)
            .filter { $0.end == nil }.map(\.app)
    }

    /// Docs was opened and closed again, but the start got its place behind the stop.
    @Test(arguments: [StudyApp.googleDocs, nil])
    func aStartFromBeforeItsStopPlaysNothing(stopped: StudyApp?) async throws {
        looks.set(20)
        try await access.stop(app: stopped)
        looks.once(10)
        await #expect(throws: TrackerAccessError.tooLate) {
            try await access.start(app: .googleDocs, mode: .overMusic)
        }
        #expect(await !player.isPlaying)
        #expect(try await open().isEmpty)

        // The next one is a new one.
        looks.set(25)
        try await access.start(app: .googleDocs, mode: .overMusic)
        #expect(await player.isPlaying)
        #expect(try await open() == [.googleDocs])
    }

    /// Quizlet was closed while Docs was opened.
    @Test func aStopOfAnotherAppRefusesNoStart() async throws {
        looks.set(20)
        try await access.stop(app: .quizlet)
        looks.once(10)
        try await access.start(app: .googleDocs, mode: .overMusic)
        #expect(await player.isPlaying)
        #expect(try await open() == [.googleDocs])
    }

    /// Docs was opened, then Quizlet, and the start of Docs got its place last.
    @Test func aStartFromBeforeANewerOneReplacesNothing() async throws {
        looks.set(20)
        let session = try await access.start(app: .quizlet, mode: .overMusic)
        looks.once(10)
        await #expect(throws: TrackerAccessError.tooLate) {
            try await access.start(app: .googleDocs, mode: .overMusic)
        }
        #expect(await player.isPlaying)
        let all = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(all.map(\.id) == [session.id] && all.allSatisfy { $0.end == nil })
    }

    /// Less than a second apart the times don't tell which came first, so the places do.
    @Test func atTheSameMomentAStartBehindAStopGoesOn() async throws {
        looks.set(20)
        try await access.stop(app: .googleDocs)
        looks.once(19.5)
        try await access.start(app: .googleDocs, mode: .overMusic)
        #expect(await player.isPlaying)
        #expect(try await open() == [.googleDocs])
    }

    /// Docs was closed and opened again, and the stop got its place behind the new start.
    @Test func aStopFromBeforeTheStartEndsNothing() async throws {
        looks.set(20)
        let session = try await access.start(app: .googleDocs, mode: .overMusic)
        looks.once(10)
        try await access.stop(app: .googleDocs)
        #expect(await player.isPlaying)
        #expect(try await open() == [.googleDocs])
        // The real one still ends it, with a confirmed end.
        looks.set(25)
        try await access.stop(app: .googleDocs)
        #expect(await !player.isPlaying)
        let all = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(all.map(\.id) == [session.id] && all.allSatisfy(\.endConfirmed))
    }

    /// The start of the session counts, not that of a later one that failed.
    @Test func aStopOfTheSameMomentEndsTheSessionAlsoAfterAFailedStart() async throws {
        looks.set(20)
        try await access.start(app: .googleDocs, mode: .overMusic)
        looks.once(-15)
        _ = try? await access.start(app: .googleDocs, mode: .overMusic)
        looks.once(19.5)
        try await access.stop(app: .googleDocs)
        #expect(await !player.isPlaying)
        #expect(try await open().isEmpty)
    }
}
