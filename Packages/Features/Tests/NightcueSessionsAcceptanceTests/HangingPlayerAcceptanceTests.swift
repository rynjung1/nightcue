import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

/// A player whose first start doesn't come back until it is let go, and then plays all the same.
private actor HangingPlayer: StudySoundPlayer {
    private(set) var isPlaying = false
    private(set) var starts = 0
    private(set) var stops = 0
    private var held: CheckedContinuation<Void, Never>?
    private let stopHangs: Bool

    init(stopHangs: Bool = false) { self.stopHangs = stopHangs }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        starts += 1
        let mine = starts
        if mine == 1, !stopHangs { await withCheckedContinuation { held = $0 } }
        // As with a real player, an older start changes nothing for a newer one.
        if mine == starts { isPlaying = true }
    }
    func stop() async {
        stops += 1
        if stopHangs { await withCheckedContinuation { held = $0 } }
        isPlaying = false
    }
    func letGo() {
        held?.resume()
        held = nil
    }
}

@Suite(.timeLimit(.minutes(1))) struct HangingPlayerAcceptanceTests {
    private let sessions: FakeStudySessionStore
    private let subject = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])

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
    }

    private func tracker(_ player: HangingPlayer) -> SessionTracker {
        SessionTracker(
            subjects: FakeSubjectStore(subjects: [subject]), sessions: sessions, player: player,
            clock: FakeClock(now: nine), calendar: Calendar(identifier: .gregorian))
    }

    /// Fails if the call takes longer than its own limits allow, with room for a slow machine.
    private func soon(_ call: () async throws -> Void) async rethrows {
        let begun = ContinuousClock.now
        try await call()
        #expect(ContinuousClock.now - begun < .seconds(20))
    }

    @Test func aStopWorksWhileAStartHangs() async throws {
        let player = HangingPlayer()
        let tracker = tracker(player)
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        try await soon { try await tracker.stop(app: .googleDocs) }
        _ = try await start.value
        #expect(await player.stops > 0)
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil)

        // The loop comes after all, when nobody studies any more.
        let before = await player.stops
        await player.letGo()
        while await player.stops == before { try await Task.sleep(for: .milliseconds(1)) }
        #expect(await !player.isPlaying)
    }

    @Test func startNightAndTheLimitWorkWhileAStartHangs() async throws {
        let player = HangingPlayer()
        let tracker = tracker(player)
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        try await soon {
            try await tracker.check()
            try await tracker.settle()
        }
        _ = try await start.value
        await player.letGo()
        while await player.isPlaying { try await Task.sleep(for: .milliseconds(1)) }
        #expect(await player.stops > 0)
    }

    @Test func aLateStartDoesNotSilenceTheNextSession() async throws {
        let player = HangingPlayer()
        let tracker = tracker(player)
        // It comes back without the loop, and the session goes on in silence.
        try await soon { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        try await tracker.start(app: .quizlet, mode: .overMusic)
        #expect(await player.isPlaying)
        await player.letGo()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await player.isPlaying)
        try await tracker.stop(app: .quizlet)
        #expect(await !player.isPlaying)
    }

    @Test func aStopOfThePlayerThatHangsHoldsNothingUp() async throws {
        let player = HangingPlayer(stopHangs: true)
        let tracker = tracker(player)
        try await soon {
            try await tracker.start(app: .googleDocs, mode: .overMusic)
            try await tracker.stop(app: .googleDocs)
            try await tracker.settle()
        }
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.allSatisfy { $0.end != nil })
        await player.letGo()
    }
}
