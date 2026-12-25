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
    let uptime: @Sendable () -> ContinuousClock.Instant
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
        let uptime: @Sendable () -> ContinuousClock.Instant = {
            zero.advanced(by: .seconds(clock.now.timeIntervalSince(nine)))
        }
        self.uptime = uptime
        tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [subject]), sessions: sessions, player: player,
            clock: clock,
            uptime: uptime,
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    var timesAsked: Int { asked.withLock { $0 } }

    var access: TrackerAccess {
        TrackerAccess(uptime: uptime) {
            self.asked.withLock { $0 += 1 }
            return self.tracker
        }
    }

    func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }
}

/// Holds back whoever comes first, as a store that is still opening does.
private actor Door {
    private var isOpen = false
    private(set) var hasSomeone = false
    private var waiting: CheckedContinuation<Void, Never>?

    func pass() async {
        guard !isOpen, !hasSomeone else { return }
        hasSomeone = true
        await withCheckedContinuation { waiting = $0 }
    }
    func open() {
        isOpen = true
        waiting?.resume()
        waiting = nil
    }
}

/// An error whose text must never reach the screen.
private struct LoudError: Error, LocalizedError {
    var errorDescription: String? { "Zanzibar Studies" }
}

private typealias Run = @Sendable (TrackerAccess) async throws -> Void

@Suite struct StudyIntentsAcceptanceTests {
    @Test func startRecordsASessionAndPlaysItsSound() async throws {
        let host = Host()
        try await StartGoogleDocsSession().run(with: host.access)
        let session = try #require(try await host.today().first)
        #expect(session.app == .googleDocs && session.mode == .overMusic && session.end == nil)
        #expect(host.player.playing == host.subject.signatureID)
    }

    @Test func stopEndsTheSessionOfItsApp() async throws {
        let host = Host()
        try await StartQuizletSession().run(with: host.access)
        // Longer without a check, and the tracker couldn't vouch for the end.
        host.clock.advance(by: 30)
        try await StopQuizletSession().run(with: host.access)
        let session = try #require(try await host.today().first)
        #expect(session.end == nine + 30 && session.endConfirmed)
        #expect(host.player.playing == nil)
    }

    /// iOS may report "Docs closed" only after "Quizlet opened".
    @Test func aLateStopOfTheEarlierAppChangesNothing() async throws {
        let host = Host()
        try await StartGoogleDocsSession().run(with: host.access)
        host.clock.advance(by: 600)
        try await StartQuizletSession().run(with: host.access)
        try await StopGoogleDocsSession().run(with: host.access)
        let running = try #require(try await host.today().first { $0.app == .quizlet })
        #expect(running.end == nil)
        #expect(host.player.playing != nil)
    }

    /// After "Delete everything" the app has another tracker.
    @Test func eachRunAsksForTheTrackerOnce() async throws {
        let host = Host()
        // The app keeps one access for as long as it runs.
        let access = host.access
        try await StartGoogleDocsSession().run(with: access)
        #expect(host.timesAsked == 1)
        try await StopGoogleDocsSession().run(with: access)
        #expect(host.timesAsked == 2)
    }

    /// For example before the first unlock after a restart.
    @Test func aStoreThatDoesNotOpenGivesAnErrorWithoutDetails() async throws {
        let closed = TrackerAccess { throw LoudError() }
        for run in [
            { try await StartGoogleDocsSession().run(with: closed) },
            { try await StopGoogleDocsSession().run(with: closed) },
        ] as [@Sendable () async throws -> Void] {
            let error = await #expect(throws: StudyIntentError.self) { try await run() }
            let text = String(localized: try #require(error).localizedStringResource)
            #expect(!text.isEmpty && !text.contains("Zanzibar"))
            #expect(!String(reflecting: error).contains("Zanzibar"))
        }
    }

    /// Docs is opened while Nightcue isn't running, and closed again before the store is open. Else the
    /// stop finds nothing, and the loop goes on without the app.
    @Test func aStopNeverOvertakesTheStartBeforeIt() async throws {
        let host = Host()
        let door = Door()
        let access = TrackerAccess(uptime: host.uptime) {
            await door.pass()
            return host.tracker
        }
        let start = Task { try await StartGoogleDocsSession().run(with: access) }
        while await !door.hasSomeone { try await Task.sleep(for: .milliseconds(1)) }
        let stop = Task { try await StopGoogleDocsSession().run(with: access) }
        try await Task.sleep(for: .milliseconds(100))
        await door.open()
        try await start.value
        try await stop.value
        #expect(host.player.playing == nil)
        let sessions = try await host.today()
        #expect(sessions.count == 1 && sessions.first?.end != nil)
    }

    @Test func eachActionIsForItsOwnApp() async throws {
        let actions: [(StudyApp, Run, Run)] = [
            (.googleDocs, StartGoogleDocsSession().run, StopGoogleDocsSession().run),
            (.quizlet, StartQuizletSession().run, StopQuizletSession().run),
            (.goodNotes, StartGoodNotesSession().run, StopGoodNotesSession().run),
            (.paper, StartPaperSession().run, StopPaperSession().run),
        ]
        for (app, start, stop) in actions {
            let host = Host()
            try await start(host.access)
            #expect(try await host.today().map(\.app) == [app])
            #expect(host.player.playing != nil, "\(app)")
            for (other, _, stopOther) in actions where other != app {
                try await stopOther(host.access)
            }
            #expect(host.player.playing != nil, "\(app)")
            try await stop(host.access)
            #expect(host.player.playing == nil, "\(app)")
        }
    }

    /// They run on a locked phone without opening the app, and Shortcuts lists them.
    @Test func theActionsAreWhatTheSetupGuideSays() {
        let actions: [(String, any AppIntent.Type)] = [
            ("Start Google Docs Session", StartGoogleDocsSession.self),
            ("Stop Google Docs Session", StopGoogleDocsSession.self),
            ("Start Quizlet Session", StartQuizletSession.self),
            ("Stop Quizlet Session", StopQuizletSession.self),
            ("Start GoodNotes Session", StartGoodNotesSession.self),
            ("Stop GoodNotes Session", StopGoodNotesSession.self),
            ("Start Paper Session", StartPaperSession.self),
            ("Stop Paper Session", StopPaperSession.self),
        ]
        for (title, action) in actions {
            #expect(String(localized: action.title) == title)
            #expect(action.supportedModes == .background, "\(title)")
            #expect(action.authenticationPolicy == .alwaysAllowed, "\(title)")
            #expect(action.isDiscoverable == true, "\(title)")
            // The kind that a widget runs in the app, where the session is. The extension has none.
            #expect(action is any AudioPlaybackIntent.Type, "\(title)")
        }
        #expect(SetupGuide.automations.map(\.actionTitle) == actions.prefix(4).map(\.0))
    }
}
