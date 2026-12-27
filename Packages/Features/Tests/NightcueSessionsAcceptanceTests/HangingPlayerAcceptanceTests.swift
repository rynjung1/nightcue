import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Synchronization
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)

private struct NoHeadphones: Error {}

/// Subjects that take their time to be read.
private struct SlowSubjects: SubjectStore {
    private let store: FakeSubjectStore
    private let whileReading: @Sendable () async -> Void

    init(subjects: [Subject], whileReading: @escaping @Sendable () async -> Void) {
        store = FakeSubjectStore(subjects: subjects)
        self.whileReading = whileReading
    }
    func all() async throws -> [Subject] {
        await whileReading()
        return try await store.all()
    }
    func save(_ subject: Subject) async throws { try await store.save(subject) }
    func delete(_ id: SubjectID) async throws { try await store.delete(id) }
    func deleteAll() async throws { try await store.deleteAll() }
}

/// Holds up whoever passes until it is open.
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
    func close() { isOpen = false }
}

/// A player whose first start doesn't come back until it is let go, and then plays all the same.
private actor HangingPlayer: StudySoundPlayer {
    private(set) var isPlaying = false
    private(set) var starts = 0
    private(set) var stops = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var heldSecond: CheckedContinuation<Void, Never>?
    private let stopHangs: Bool
    private let secondFails: Bool

    /// - Parameter secondFails: The second start waits too, and then throws. A loop of the first that
    ///   began meanwhile plays on: the worst a player could do.
    init(stopHangs: Bool = false, secondFails: Bool = false) {
        self.stopHangs = stopHangs
        self.secondFails = secondFails
    }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        starts += 1
        let mine = starts
        if mine == 1, !stopHangs { await withCheckedContinuation { held.append($0) } }
        if mine == 2, secondFails {
            await withCheckedContinuation { heldSecond = $0 }
            throw NoHeadphones()
        }
        // As with a real player, an older start changes nothing for a newer one.
        if mine == starts || secondFails { isPlaying = true }
    }
    func stop() async {
        stops += 1
        if stopHangs { await withCheckedContinuation { held.append($0) } }
        isPlaying = false
    }
    func letSecondFail() {
        heldSecond?.resume()
        heldSecond = nil
    }
    func letGo() {
        for one in held { one.resume() }
        held = []
    }
}

/// Counts how often a tracker has read its clock.
private final class Looks: Sendable {
    private let state = Mutex(0)
    var count: Int { state.withLock { $0 } }
    func add() { state.withLock { $0 += 1 } }
}

/// A player that plays at once, and lets iOS suspend the app for 3 s while it is asked whether it plays.
private actor SuspendedPlayer: StudySoundPlayer {
    private let clock: FakeClock
    private var isOn = false
    private var isNext = false

    init(clock: FakeClock) { self.clock = clock }

    var isPlaying: Bool {
        if isNext {
            isNext = false
            clock.advance(by: 3)
        }
        return isOn
    }
    func start(signature: SignatureID, mode: ListeningMode) async throws { isOn = true }
    func stop() async { isOn = false }
    func suspendAtTheNextLook() { isNext = true }
}

/// The limits count on the clock of the tracker, which only the test moves. So none of them can pass
/// because the machine is slow, and none of these tests measures real time.
@Suite(.timeLimit(.minutes(5))) struct HangingPlayerAcceptanceTests {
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

    /// Its clock that can't be set goes with the other one, so that a test can let hours pass.
    private func tracker(
        _ player: any StudySoundPlayer, subjects: (any SubjectStore)? = nil,
        clock: FakeClock, looks: Looks = Looks()
    ) -> SessionTracker {
        let zero = ContinuousClock.now
        return SessionTracker(
            subjects: subjects ?? FakeSubjectStore(subjects: [subject]), sessions: sessions,
            player: player, clock: clock,
            uptime: {
                let now = clock.now
                looks.add()
                return zero.advanced(by: .seconds(now.timeIntervalSince(nine)))
            },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    /// A start whose player hangs until its limit has passed. The session goes on in silence.
    private func startThatHangs(
        _ tracker: SessionTracker, _ player: HangingPlayer, _ clock: FakeClock
    ) async throws {
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        clock.advance(by: 8)
        _ = try await start.value
    }

    @Test func aStopWorksWhileAStartHangs() async throws {
        let (player, clock) = (HangingPlayer(), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        let stop = Task { try await tracker.stop(app: .googleDocs) }
        clock.advance(by: 8)
        try await stop.value
        _ = try await start.value
        #expect(await player.stops > 0)
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil)
        try await expectSilenceAfterLettingGo(player)
    }

    /// What Start Night asks of the tracker. That the app's gate waits only so long is ws0's test.
    @Test func settlingWorksWhileAStartHangs() async throws {
        let (player, clock) = (HangingPlayer(), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        let settling = Task { try await tracker.settle() }
        clock.advance(by: 8)
        try await settling.value
        _ = try await start.value
        try await expectSilenceAfterLettingGo(player)
    }

    @Test func theLimitEndsASessionWhoseStartHung() async throws {
        let (player, clock) = (HangingPlayer(), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        try await startThatHangs(tracker, player, clock)
        let before = await player.stops
        clock.advance(by: 2 * 3600 + 60)
        try await tracker.check()
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil && today.first?.endConfirmed == false)
        #expect(await player.stops > before)
        try await expectSilenceAfterLettingGo(player)
    }

    /// Ryan is studying and the loop plays. That iOS held up one question about it changes nothing.
    @Test(arguments: [false, true]) func aLookThatIsHeldUpDoesNotCountAsSilence(
        isStop: Bool
    ) async throws {
        let clock = FakeClock(now: nine)
        let player = SuspendedPlayer(clock: clock)
        let tracker = tracker(player, clock: clock)
        try await tracker.start(app: .googleDocs, mode: .overMusic)
        await player.suspendAtTheNextLook()
        if !isStop {
            // One silent check could be a change of headphones, two can't.
            try await tracker.check()
            clock.advance(by: 15)
            await player.suspendAtTheNextLook()
            try await tracker.check()
        }
        try await tracker.stop(app: .googleDocs)
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil && today.first?.endConfirmed == true)
    }

    /// iOS can suspend the app in the middle of a start. Awake again, nobody expects the sound.
    @Test(arguments: [3600.0, 60]) func aStartThatIsHeldUpOnTheWayPlaysNothing(
        seconds: TimeInterval
    ) async throws {
        let player = FakeStudySoundPlayer()
        let clock = FakeClock(now: nine)
        let subjects = SlowSubjects(subjects: [subject]) { clock.advance(by: seconds) }
        let tracker = tracker(player, subjects: subjects, clock: clock)
        try await tracker.start(app: .googleDocs, mode: .overMusic)
        #expect(!player.calls.contains { if case .start = $0 { true } else { false } })
        #expect(await !player.isPlaying)
        // It was a session all the same, and it can be ended.
        try await tracker.stop(app: .googleDocs)
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil)
    }

    /// The same, but the app is suspended while the start waits behind another call.
    @Test func aStartThatIsHeldUpInTheQueuePlaysNothing() async throws {
        let player = FakeStudySoundPlayer()
        let clock = FakeClock(now: nine)
        let (door, looks) = (Door(), Looks())
        let tracker = tracker(
            player, subjects: SlowSubjects(subjects: [subject]) { await door.pass() }, clock: clock,
            looks: looks)
        let first = Task { try? await tracker.confirm(subject: UUID(), for: UUID()) }
        await door.waitForSomeone()
        let before = looks.count
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        try await untilItWaits(looks, before)
        clock.advance(by: 3600)
        await door.open()
        await first.value
        _ = try await start.value
        #expect(!player.calls.contains { if case .start = $0 { true } else { false } })
        #expect(await !player.isPlaying)
        try await tracker.stop(app: .googleDocs)
    }

    /// Paper's stop is the real end, also behind a start that hangs, which takes about 13 s. But not
    /// if nobody knows any more when it was.
    @Test(arguments: [(13.0, true), (30, true), (31, false), (3600, false)])
    func aStopThatWaitsTooLongInTheQueueConfirmsNoEnd(
        seconds: TimeInterval, isConfirmed: Bool
    ) async throws {
        let clock = FakeClock(now: nine)
        let (door, looks) = (Door(), Looks())
        let tracker = tracker(
            FakeStudySoundPlayer(),
            subjects: SlowSubjects(subjects: [subject]) { await door.pass() }, clock: clock,
            looks: looks)
        await door.open()
        try await tracker.start(app: .paper, mode: .alone)
        await door.close()
        let first = Task { try? await tracker.confirm(subject: UUID(), for: UUID()) }
        await door.waitForSomeone()
        let before = looks.count
        let stop = Task { try await tracker.stop(app: .paper) }
        try await untilItWaits(looks, before)
        clock.advance(by: seconds)
        await door.open()
        await first.value
        try await stop.value
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(today.count == 1 && today.first?.end != nil)
        #expect(today.first?.endConfirmed == isConfirmed)
    }

    /// The loop comes after all. Only one more stop shows that it was noticed.
    private func expectSilenceAfterLettingGo(_ player: HangingPlayer) async throws {
        let before = await player.stops
        await player.letGo()
        while await player.stops == before { try await Task.sleep(for: .milliseconds(1)) }
        #expect(await !player.isPlaying)
    }

    /// A call reads the clock when it arrives. The one before it waits at the door and reads nothing.
    private func untilItWaits(_ looks: Looks, _ before: Int) async throws {
        while looks.count == before { try await Task.sleep(for: .milliseconds(1)) }
    }

    @Test func aLateStartIsSilencedIfTheNewerOneFails() async throws {
        let (player, clock) = (HangingPlayer(secondFails: true), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        try await startThatHangs(tracker, player, clock)
        let second = Task { try await tracker.start(app: .quizlet, mode: .overMusic) }
        while await player.starts < 2 { try await Task.sleep(for: .milliseconds(1)) }
        // The first comes back and plays. The second is still waiting for headphones, and finds none.
        await player.letGo()
        while await !player.isPlaying { try await Task.sleep(for: .milliseconds(1)) }
        try await Task.sleep(for: .milliseconds(100))
        await player.letSecondFail()
        _ = try await second.value
        #expect(await !player.isPlaying)
        try await tracker.stop(app: .quizlet)
    }

    /// The player may take its full 5 s for Bluetooth headphones, and the way to it takes time too.
    @Test func aStartThatNeedsAllOfThePlayersTimeStillPlays() async throws {
        let (player, clock) = (HangingPlayer(), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        let start = Task { try await tracker.start(app: .googleDocs, mode: .overMusic) }
        while await player.starts == 0 { try await Task.sleep(for: .milliseconds(1)) }
        let before = await player.stops
        clock.advance(by: 6)
        await player.letGo()
        _ = try await start.value
        #expect(await player.isPlaying)
        #expect(await player.stops == before)
        try await tracker.stop(app: .googleDocs)
        #expect(await !player.isPlaying)
    }

    @Test func aLateStartDoesNotSilenceTheNextSession() async throws {
        let (player, clock) = (HangingPlayer(), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        // It comes back without the loop, and the session goes on in silence.
        try await startThatHangs(tracker, player, clock)
        try await tracker.start(app: .quizlet, mode: .overMusic)
        #expect(await player.isPlaying)
        await player.letGo()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await player.isPlaying)
        try await tracker.stop(app: .quizlet)
        #expect(await !player.isPlaying)
    }

    @Test func aStopOfThePlayerThatHangsHoldsNothingUp() async throws {
        let (player, clock) = (HangingPlayer(stopHangs: true), FakeClock(now: nine))
        let tracker = tracker(player, clock: clock)
        // Each stop hangs until its limit has passed.
        let time = Task {
            var passed = 0
            while !Task.isCancelled {
                if await player.stops > passed {
                    passed += 1
                    clock.advance(by: 3)
                }
                try? await Task.sleep(for: .milliseconds(1))
            }
        }
        defer { time.cancel() }
        try await tracker.start(app: .googleDocs, mode: .overMusic)
        try await tracker.stop(app: .googleDocs)
        try await tracker.settle()
        let today = try await sessions.sessions(from: nine, to: .distantFuture)
        #expect(!today.isEmpty && today.allSatisfy { $0.end != nil })
        await player.letGo()
    }
}
