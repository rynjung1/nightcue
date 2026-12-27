import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Synchronization
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

private struct StoreIsShut: Error {}

/// Holds up whoever passes until it is open, as stores that are still opening do.
private actor Door {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }
    func waitForSomeone() async {
        while waiting.isEmpty { try? await Task.sleep(for: .milliseconds(1)) }
    }
    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

/// The start and stop buttons in the app. They go the same way as the actions in Shortcuts, so that
/// neither can overtake the other.
@Suite(.timeLimit(.minutes(5))) struct AppButtonAcceptanceTests {
    private let subject = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])
    private let sessions: FakeStudySessionStore
    private let player = FakeStudySoundPlayer()
    private let tracker: SessionTracker
    /// It stands still, so no limit passes on a slow machine.
    private let uptime: @Sendable () -> ContinuousClock.Instant

    init() {
        let subject = subject
        // The last choice for each app makes the guess.
        sessions = FakeStudySessionStore(
            sessions: StudyApp.allCases.map {
                StudySession(
                    id: UUID(), app: $0, subjectID: subject.id, subjectConfirmed: true,
                    mode: .alone, start: nine - 48 * 3600, end: nine - 47 * 3600,
                    endConfirmed: true)
            })
        let zero = ContinuousClock.now
        uptime = { zero }
        tracker = SessionTracker(
            subjects: FakeSubjectStore(subjects: [subject]), sessions: sessions, player: player,
            clock: FakeClock(now: nine), uptime: uptime,
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    private func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }

    @Test func aButtonStartsInItsModeAndReturnsTheSession() async throws {
        let access = TrackerAccess(uptime: uptime) { [tracker] in tracker }
        let session = try await access.start(app: .googleDocs, mode: .alone)
        #expect(session.app == .googleDocs && session.mode == .alone && session.end == nil)
        #expect(session.subjectID == subject.id)
        #expect(player.calls.contains(.start(signature: subject.signatureID, mode: .alone)))
        #expect(try await today().map(\.id) == [session.id])
        try await access.stop(app: .googleDocs)
        #expect(await !player.isPlaying)
        #expect(try await today().first?.end != nil)
    }

    @Test func aStopWithoutAnAppEndsWhateverRuns() async throws {
        let access = TrackerAccess(uptime: uptime) { [tracker] in tracker }
        try await access.start(app: .paper, mode: .overMusic)
        try await access.stop(app: .quizlet)
        #expect(try await today().first?.end == nil)
        try await access.stop(app: nil)
        #expect(await !player.isPlaying)
        #expect(try await today().first?.end != nil)
    }

    /// The button is tapped while the stores open, and the study app is closed before they are.
    @Test func aStopAfterTheTapEndsTheSessionOfTheButton() async throws {
        let door = Door()
        let access = TrackerAccess(uptime: uptime) { [tracker] in
            await door.pass()
            return tracker
        }
        let start = Task { try await access.start(app: .googleDocs, mode: .overMusic) }
        await door.waitForSomeone()
        let stop = Task { try await StopGoogleDocsSession().run(with: access) }
        // Nothing outside shows that it waits, so give it time to get there.
        try await Task.sleep(for: .milliseconds(500))
        await door.open()
        _ = try await start.value
        try await stop.value
        #expect(await !player.isPlaying)
        #expect(try await today().allSatisfy { $0.end != nil })
    }

    @Test func aTapAfterAStopGoesOn() async throws {
        let door = Door()
        let access = TrackerAccess(uptime: uptime) { [tracker] in
            await door.pass()
            return tracker
        }
        let stop = Task { try await StopGoogleDocsSession().run(with: access) }
        await door.waitForSomeone()
        let start = Task { try await access.start(app: .googleDocs, mode: .overMusic) }
        try await Task.sleep(for: .milliseconds(500))
        await door.open()
        try await stop.value
        let session = try await start.value
        #expect(await player.isPlaying)
        #expect(try await today().first { $0.id == session.id }?.end == nil)
        try await access.stop(app: nil)
    }

    /// The 30 seconds of the access that the app makes, to the second. The clock moves only here.
    @Test(arguments: [29, 30]) func aTapWaits30SecondsForTheStores(seconds: Int) async throws {
        let door = Door()
        let passed = Mutex(Duration.zero)
        let access = TrackerAccess(uptime: { [uptime] in uptime() + passed.withLock { $0 } }) {
            [tracker] in
            await door.pass()
            return tracker
        }
        let start = Task { try await access.start(app: .googleDocs, mode: .overMusic) }
        await door.waitForSomeone()
        passed.withLock { $0 = .seconds(seconds) }
        await door.open()
        if seconds < 30 {
            _ = try await start.value
        } else {
            await #expect(throws: TrackerAccessError.tooLate) { try await start.value }
        }
        #expect(await player.isPlaying == (seconds < 30))
        #expect(try await today().count == (seconds < 30 ? 1 : 0))
        await player.stop()
    }

    /// The app's own screen may say more than an action on a locked phone.
    @Test func aButtonGetsTheErrorAsItIs() async throws {
        let access = TrackerAccess(uptime: uptime) { throw StoreIsShut() }
        await #expect(throws: StoreIsShut.self) {
            try await access.start(app: .googleDocs, mode: .alone)
        }
        await #expect(throws: StoreIsShut.self) { try await access.stop(app: nil) }
        await #expect(throws: StudyIntentError.notStarted) {
            try await StartGoogleDocsSession().run(with: access)
        }
    }
}
