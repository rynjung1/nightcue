import AppIntents
import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Synchronization
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

/// The app as an intent sees it: fakes behind one tracker, and how often it was asked for.
private final class Host: Sendable {
    let subject = Subject(
        id: UUID(), name: "Zanzibar Studies", signatureID: SignatureID(rawValue: "sig-a"),
        studyApps: [], schedule: [])
    let sessions: FakeStudySessionStore
    let player = FakeStudySoundPlayer()
    let clock = FakeClock(now: nine)
    let tracker: SessionTracker
    private let asked = Mutex(0)

    init() {
        let subject = subject
        // The last choice for each app makes the guess.
        let old = StudyApp.allCases.map {
            StudySession(
                id: UUID(), app: $0, subjectID: subject.id, subjectConfirmed: true, mode: .alone,
                start: nine - 48 * 3600, end: nine - 47 * 3600, endConfirmed: true)
        }
        sessions = FakeStudySessionStore(sessions: old)
        let (clock, zero) = (clock, ContinuousClock.now)
        tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [subject]), sessions: sessions, player: player,
            clock: clock,
            uptime: { zero.advanced(by: .seconds(clock.now.timeIntervalSince(nine))) },
            calendar: Calendar(identifier: .gregorian))
    }

    var timesAsked: Int { asked.withLock { $0 } }

    var access: TrackerAccess {
        TrackerAccess {
            self.asked.withLock { $0 += 1 }
            return self.tracker
        }
    }

    func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }
}

/// An error whose text must never reach the screen.
private struct LoudError: Error, LocalizedError {
    var errorDescription: String? { "Zanzibar Studies" }
}

@Suite struct StudyIntentsAcceptanceTests {
    @Test func startRecordsASessionAndPlaysItsSound() async throws {
        let host = Host()
        try await StartStudySession(app: .googleDocs).run(with: host.access)
        let session = try #require(try await host.today().first)
        #expect(session.app == .googleDocs && session.mode == .overMusic && session.end == nil)
        #expect(host.player.playing == host.subject.signatureID)
    }

    @Test func stopEndsTheSessionOfItsApp() async throws {
        let host = Host()
        try await StartStudySession(app: .quizlet).run(with: host.access)
        // Longer without a check, and the tracker couldn't vouch for the end.
        host.clock.advance(by: 30)
        try await StopStudySession(app: .quizlet).run(with: host.access)
        let session = try #require(try await host.today().first)
        #expect(session.end == nine + 30 && session.endConfirmed)
        #expect(host.player.playing == nil)
    }

    /// iOS may report "Docs closed" only after "Quizlet opened".
    @Test func aLateStopOfTheEarlierAppChangesNothing() async throws {
        let host = Host()
        try await StartStudySession(app: .googleDocs).run(with: host.access)
        host.clock.advance(by: 600)
        try await StartStudySession(app: .quizlet).run(with: host.access)
        try await StopStudySession(app: .googleDocs).run(with: host.access)
        let running = try #require(try await host.today().first { $0.app == .quizlet })
        #expect(running.end == nil)
        #expect(host.player.playing != nil)
    }

    /// After "Delete everything" the app has another tracker.
    @Test func eachRunAsksForTheTrackerOnce() async throws {
        let host = Host()
        try await StartStudySession(app: .googleDocs).run(with: host.access)
        #expect(host.timesAsked == 1)
        try await StopStudySession(app: .googleDocs).run(with: host.access)
        #expect(host.timesAsked == 2)
    }

    /// For example before the first unlock after a restart.
    @Test func aStoreThatDoesNotOpenGivesAnErrorWithoutDetails() async throws {
        let closed = TrackerAccess { throw LoudError() }
        for run in [
            { try await StartStudySession(app: .googleDocs).run(with: closed) },
            { try await StopStudySession(app: .googleDocs).run(with: closed) },
        ] as [@Sendable () async throws -> Void] {
            let error = await #expect(throws: StudyIntentError.self) { try await run() }
            let text = String(localized: try #require(error).localizedStringResource)
            #expect(!text.isEmpty && !text.contains("Zanzibar"))
            #expect(!String(reflecting: error).contains("Zanzibar"))
        }
    }

    /// The setup guide names these actions, and both run on a locked phone without opening the app.
    @Test func bothAreWhatTheSetupGuideSays() {
        #expect(String(localized: StartStudySession.title) == SetupGuide.startActionTitle)
        #expect(String(localized: StopStudySession.title) == SetupGuide.stopActionTitle)
        #expect(StartStudySession.supportedModes == .background)
        #expect(StopStudySession.supportedModes == .background)
        #expect(StartStudySession.authenticationPolicy == .alwaysAllowed)
        #expect(StopStudySession.authenticationPolicy == .alwaysAllowed)
        #expect(StartStudySession.isDiscoverable && StopStudySession.isDiscoverable)
    }

    @Test func theChoicesAreTheAppsThatCanBeStartedFromOutside() {
        #expect(
            Set(StudyAppChoice.allCases.map(\.app)) == [.goodNotes, .googleDocs, .quizlet, .paper])
        #expect(StudyAppChoice.allCases.count == 4)
        for choice in StudyAppChoice.allCases {
            #expect(StudyAppChoice.caseDisplayRepresentations[choice] != nil, "\(choice)")
        }
    }
}
