import AppIntents
import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

@testable import NightcueSessions

private struct Refused: Error {}
private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let math = Subject(
    id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
    schedule: [])

private struct Rig {
    let sessions = FakeStudySessionStore(sessions: [
        StudySession(
            id: UUID(), app: .googleDocs, subjectID: math.id, subjectConfirmed: true, mode: .alone,
            start: nine - 90_000, end: nine - 89_000, endConfirmed: true)
    ])
    let player = FakeStudySoundPlayer()
    let clock = FakeClock(now: nine)
    private let zero = ContinuousClock.now
    var uptime: @Sendable () -> ContinuousClock.Instant {
        { [clock, zero] in zero + .seconds(clock.now.timeIntervalSince(nine)) }
    }

    func tracker() -> SessionTracker {
        SessionTracker(
            subjects: FakeSubjectStore(subjects: [math]), sessions: sessions, player: player,
            clock: clock,
            uptime: uptime,
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }
    func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }
}

/// Holds nothing, and tells whether anyone else does.
private struct Weak {
    weak var tracker: SessionTracker?
}

/// One test at a time: an access that is set on one action is set for every action of the process
/// (seen on iOS 26.5), so two tests would get each other's. No other suite may set one.
@Suite(.serialized, .timeLimit(.minutes(5))) struct StudyIntentsTests {
    /// What iOS calls. It fills in a registered access only when it runs an action itself; read in a
    /// test, that ends the process. So the access is set here.
    @Test func performDoesTheRun() async throws {
        let rig = Rig()
        let tracker = rig.tracker()
        let access = TrackerAccess(uptime: rig.uptime) { tracker }
        let start = StartGoogleDocsSession()
        start.access = access
        _ = try await start.perform()
        #expect(rig.player.playing == math.signatureID)
        rig.clock.advance(by: 30)
        let stop = StopGoogleDocsSession()
        stop.access = access
        _ = try await stop.perform()
        #expect(rig.player.playing == nil)
        #expect(try await rig.today().map(\.end) == [nine + 30])
        stop.access = TrackerAccess(uptime: rig.uptime) { throw Refused() }
        await #expect(throws: StudyIntentError.notStopped) { _ = try await stop.perform() }
    }

    @Test func performOfEachActionIsForItsOwnApp() async throws {
        func perform<Action: AppIntent>(
            _ action: Action, _ property: ReferenceWritableKeyPath<Action, TrackerAccess>,
            _ access: TrackerAccess
        ) async throws {
            action[keyPath: property] = access
            _ = try await action.perform()
        }
        for app in [StudyApp.googleDocs, .quizlet, .goodNotes, .paper] {
            let rig = Rig()
            let tracker = rig.tracker()
            let access = TrackerAccess(uptime: rig.uptime) { tracker }
            switch app {
            case .googleDocs: try await perform(StartGoogleDocsSession(), \.access, access)
            case .quizlet: try await perform(StartQuizletSession(), \.access, access)
            case .goodNotes: try await perform(StartGoodNotesSession(), \.access, access)
            default: try await perform(StartPaperSession(), \.access, access)
            }
            #expect(try await rig.today().map(\.app) == [app])
            #expect(try await rig.today().first?.end == nil, "\(app)")
            rig.clock.advance(by: 30)
            switch app {
            case .googleDocs: try await perform(StopGoogleDocsSession(), \.access, access)
            case .quizlet: try await perform(StopQuizletSession(), \.access, access)
            case .goodNotes: try await perform(StopGoodNotesSession(), \.access, access)
            default: try await perform(StopPaperSession(), \.access, access)
            }
            // The stop of another app would have changed nothing.
            #expect(try await rig.today().first?.end == nine + 30, "\(app)")
        }
    }

    /// The store refuses, not only its opening.
    @Test func anErrorOfTheTrackerIsReplacedToo() async throws {
        let rig = Rig()
        let tracker = rig.tracker()
        let access = TrackerAccess(uptime: rig.uptime) { tracker }
        rig.sessions.failNext(with: Refused())
        await #expect(throws: StudyIntentError.notStarted) {
            try await StartGoogleDocsSession().run(with: access)
        }
        #expect(rig.player.playing == nil)
        try await StartGoogleDocsSession().run(with: access)
        rig.sessions.failNext(with: Refused())
        await #expect(throws: StudyIntentError.notStopped) {
            try await StopGoogleDocsSession().run(with: access)
        }
        #expect(rig.player.playing == nil)
    }

    @Test func silenceIsNoFailure() async throws {
        let rig = Rig()
        let tracker = rig.tracker()
        let access = TrackerAccess(uptime: rig.uptime) { tracker }
        // Without headphones, and then without a subject to guess.
        rig.player.failNext(with: Refused())
        try await StartGoogleDocsSession().run(with: access)
        #expect(rig.player.playing == nil)
        try await StartPaperSession().run(with: access)
        #expect(rig.player.playing == nil)
        let sessions = try await rig.today()
        #expect(sessions.map(\.app).sorted { $0.rawValue < $1.rawValue } == [.googleDocs, .paper])
        #expect(sessions.first { $0.app == .paper }?.subjectID == nil)
    }

    /// After "Delete everything" the old tracker has to go, as it holds the old stores.
    @Test func noActionKeepsTheTracker() async throws {
        let rig = Rig()
        let last = LastTracker(rig: rig)
        let start = StartGoogleDocsSession()
        let stop = StopGoogleDocsSession()
        // One for the whole test, as the app keeps one.
        let access = last.access
        try await start.run(with: access)
        // The time limit fails the test if it is never let go.
        while last.isHeld { try await Task.sleep(for: .milliseconds(1)) }
        try await stop.run(with: access)
        while last.isHeld { try await Task.sleep(for: .milliseconds(1)) }
        // Both actions still exist here, so they hold none.
        _ = (start, stop)
    }

    /// Shortcuts keeps these in what Ryan has set up.
    @Test func theActionsKeepTheirNamesForEver() {
        let names = [
            StartGoogleDocsSession.persistentIdentifier, StopGoogleDocsSession.persistentIdentifier,
            StartQuizletSession.persistentIdentifier, StopQuizletSession.persistentIdentifier,
            StartGoodNotesSession.persistentIdentifier, StopGoodNotesSession.persistentIdentifier,
            StartPaperSession.persistentIdentifier, StopPaperSession.persistentIdentifier,
        ]
        #expect(
            names == [
                "StartGoogleDocsSession", "StopGoogleDocsSession", "StartQuizletSession",
                "StopQuizletSession", "StartGoodNotesSession", "StopGoodNotesSession",
                "StartPaperSession", "StopPaperSession",
            ])
    }

    @Test func eachErrorSaysWhatDidNotWork() {
        let (start, stop) = (StudyIntentError.notStarted, StudyIntentError.notStopped)
        #expect(String(localized: start.localizedStringResource).contains("started"))
        #expect(String(localized: stop.localizedStringResource).contains("stopped"))
    }
}

/// Gives a new tracker each time, and only knows whether the last one is still there.
private final class LastTracker: Sendable {
    private let rig: Rig
    private let last = Mutex(Weak())

    init(rig: Rig) { self.rig = rig }
    var isHeld: Bool { last.withLock { $0.tracker != nil } }
    var access: TrackerAccess {
        TrackerAccess(uptime: rig.uptime) {
            let tracker = self.rig.tracker()
            self.last.withLock { $0.tracker = tracker }
            return tracker
        }
    }
}
