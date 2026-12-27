import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

/// A player that says false for a while although its loop goes on, as the contract allows.
private actor DoubtfulPlayer: StudySoundPlayer {
    private(set) var playing: SignatureID?
    private(set) var questions = 0
    private var doubtful = 0
    private var silentUntil: ContinuousClock.Instant?

    func start(signature: SignatureID, mode: ListeningMode) {
        playing = signature
        (doubtful, silentUntil) = (0, nil)
    }
    func stop() { playing = nil }
    /// The loop stops by itself, for good.
    func breakOff() { playing = nil }
    /// The next answers are false.
    func doubt(_ answers: Int) { (doubtful, questions) = (answers, 0) }
    /// Every answer is false for this long, as while the loop moves to other headphones.
    func beSilent(for time: Duration) { silentUntil = .now + time }

    var isPlaying: Bool {
        questions += 1
        if doubtful > 0 {
            doubtful -= 1
            return false
        }
        if let silentUntil, .now < silentUntil { return false }
        return playing != nil
    }
}

/// A single false of the player isn't believed at once.
@Suite(.disabled("waits for task 6h"), .timeLimit(.minutes(2))) struct BriefSilenceAcceptanceTests {
    private let player = DoubtfulPlayer()
    private let clock = FakeClock(now: nine)
    private let sessions = FakeStudySessionStore(
        sessions: StudyApp.allCases.map {
            StudySession(
                id: UUID(), app: $0, subjectID: Self.first.id, subjectConfirmed: true,
                mode: .alone, start: nine - 48 * 3600, end: nine - 47 * 3600, endConfirmed: true)
        })
    private let tracker: SessionTracker

    private static let first = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])
    private static let second = Subject(
        id: UUID(), name: "Another", signatureID: SignatureID(rawValue: "sig-b"), studyApps: [],
        schedule: [])

    init() {
        // It stands still: the tracker must come to an end all the same.
        let zero = ContinuousClock.now
        tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [Self.first, Self.second]), sessions: sessions,
            player: player, clock: clock, uptime: { zero },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    private func saved(_ id: UUID) async throws -> StudySession {
        try #require(
            try await sessions.sessions(from: nine, to: .distantFuture).first { $0.id == id })
    }

    @Test func oneFalseAtAStopLeavesTheEndConfirmed() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        await player.doubt(1)
        try await tracker.stop(app: .googleDocs)
        #expect(try await saved(session.id).endConfirmed)
        #expect(await player.playing == nil)
    }

    /// The loop moves to other headphones, which takes up to 2 s.
    @Test func aChangeOfHeadphonesAtAStopLeavesTheEndConfirmed() async throws {
        let session = try await tracker.start(app: .quizlet, mode: .alone)
        await player.beSilent(for: .seconds(2))
        try await tracker.stop(app: .quizlet)
        #expect(try await saved(session.id).endConfirmed)
        #expect(await player.playing == nil)
    }

    @Test func aLoopThatIsGoneStillLeavesTheEndOpen() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        await player.breakOff()
        let began = ContinuousClock.now
        try await tracker.stop(app: .googleDocs)
        let after = try await saved(session.id)
        #expect(after.end != nil && !after.endConfirmed)
        #expect(began.duration(to: .now) < .seconds(20))
    }

    /// The end of a session on paper doesn't depend on the loop, so nobody waits for an answer.
    @Test func aStopThatNeedsNoAnswerDoesNotAskAgain() async throws {
        let session = try await tracker.start(app: .paper, mode: .alone)
        await player.breakOff()
        await player.doubt(0)
        try await tracker.stop(app: .paper)
        #expect(await player.questions <= 1)
        #expect(try await saved(session.id).endConfirmed)
    }

    @Test func oneFalseAtAChangeOfTheSubjectStillPlaysTheNewOne() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        #expect(await player.playing == Self.first.signatureID)
        await player.doubt(1)
        try await tracker.confirm(subject: Self.second.id, for: session.id)
        #expect(await player.playing == Self.second.signatureID)
    }

    @Test func aLoopThatIsGoneDoesNotComeBackWithAnotherSubject() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        await player.breakOff()
        try await tracker.confirm(subject: Self.second.id, for: session.id)
        #expect(await player.playing == nil)
    }
}

/// The same for the checks, on a clock that goes on between them.
@Suite(.disabled("waits for task 6h"), .timeLimit(.minutes(2)))
struct BriefSilenceChecksAcceptanceTests {
    @Test func twoUnluckyChecksDoNotLoseTheSession() async throws {
        let player = DoubtfulPlayer()
        let subject = Subject(
            id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"),
            studyApps: [], schedule: [])
        let sessions = FakeStudySessionStore(sessions: [
            StudySession(
                id: UUID(), app: .googleDocs, subjectID: subject.id, subjectConfirmed: true,
                mode: .alone, start: nine - 48 * 3600, end: nine - 47 * 3600, endConfirmed: true)
        ])
        let clock = FakeClock(now: nine)
        let zero = ContinuousClock.now
        let tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [subject]), sessions: sessions, player: player,
            clock: clock, uptime: { zero + .seconds(clock.now.timeIntervalSince(nine)) },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        for _ in 1...2 {
            clock.advance(by: 15)
            await player.doubt(1)
            try await tracker.check()
        }
        clock.advance(by: 15)
        try await tracker.stop(app: .googleDocs)
        let all = try await sessions.sessions(from: nine, to: .distantFuture)
        let after = try #require(all.first { $0.id == session.id })
        #expect(after.endConfirmed && after.end == nine + 45)
    }
}
