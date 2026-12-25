import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

@testable import NightcueSessions

private struct Refused: Error {}
private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let signature = SignatureID(rawValue: "sig-a")
private let math = Subject(
    id: UUID(), name: "Made-up", signatureID: signature, studyApps: [], schedule: [])

/// Lets nobody through until it is opened.
private actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }
    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

/// Plays whenever a start comes back, also an old one. Each start and each stop can be held.
private actor SlowPlayer: StudySoundPlayer {
    private(set) var log: [String] = []
    private var sounds = false
    private var starts = 0
    private let startGates: [Int: Gate]
    private let stopGate: Gate?
    private let lookGate: Gate?
    private let lateFails: Bool

    init(
        startGates: [Int: Gate] = [:], stopGate: Gate? = nil, lookGate: Gate? = nil,
        lateFails: Bool = false
    ) {
        self.startGates = startGates
        self.stopGate = stopGate
        self.lookGate = lookGate
        self.lateFails = lateFails
    }

    var isSounding: Bool { sounds }
    var isPlaying: Bool {
        get async {
            await lookGate?.pass()
            return sounds
        }
    }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        starts += 1
        let number = starts
        log.append("start \(number)")
        if let gate = startGates[number] {
            await gate.pass()
            if lateFails { throw Refused() }
        }
        sounds = true
        log.append("plays \(number)")
    }
    func stop() async {
        log.append("stop")
        await stopGate?.pass()
        sounds = false
        log.append("silent")
    }
}

/// Waits until it is so. The time limit of the suite fails a test in which it never is.
private func until(_ isSo: () async throws -> Bool) async throws {
    while try await !isSo() { try await Task.sleep(for: .milliseconds(1)) }
}

@Suite(.timeLimit(.minutes(1))) struct PatientPlayerTests {
    private func patient(_ player: SlowPlayer, stopLimit: Duration = .seconds(20)) -> PatientPlayer
    {
        PatientPlayer(
            player, startLimit: .milliseconds(100), stopLimit: stopLimit,
            lookLimit: .milliseconds(100))
    }

    @Test func aStartThatTakesTooLongIsStoppedNowAndWhenItComes() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        let patient = patient(player)
        #expect(await !patient.start(signature: signature, mode: .alone))
        #expect(await player.log == ["start 1", "stop", "silent"])
        await gate.open()
        try await until { await player.log.count == 6 }
        #expect(await player.log.suffix(3) == ["plays 1", "stop", "silent"])
    }

    @Test func aLateStartThatFailsNeedsNoStop() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate], lateFails: true)
        #expect(await !patient(player).start(signature: signature, mode: .alone))
        await gate.open()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await player.log == ["start 1", "stop", "silent"])
    }

    @Test func aLateStartLeavesANewerLoopAlone() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        let patient = patient(player)
        #expect(await !patient.start(signature: signature, mode: .alone))
        #expect(await patient.start(signature: signature, mode: .alone))
        await gate.open()
        try await until { await player.log.last == "plays 1" }
        try await Task.sleep(for: .milliseconds(100))
        #expect(await player.log.last == "plays 1")
        #expect(await player.isSounding)
    }

    /// The newer loop is over, so there is none to spare.
    @Test func aLateStartIsStoppedAfterANewerOneWasToo() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        let patient = patient(player)
        #expect(await !patient.start(signature: signature, mode: .alone))
        #expect(await patient.start(signature: signature, mode: .alone))
        await patient.stop()
        await gate.open()
        try await until { await player.log.suffix(3) == ["plays 1", "stop", "silent"] }
        #expect(await !player.isSounding)
    }

    /// The stop for the late start is on its way while the next session starts.
    @Test func aNewStartWaitsForTheStopOfALateOne() async throws {
        let (late, stop) = (Gate(), Gate())
        let player = SlowPlayer(startGates: [1: late], stopGate: stop)
        // Its own stop is held too, so only the short limit ends the first start.
        let patient = patient(player, stopLimit: .milliseconds(500))
        #expect(await !patient.start(signature: signature, mode: .alone))
        await late.open()
        try await until { await player.log.filter { $0 == "stop" }.count == 2 }
        let next = Task { await patient.start(signature: signature, mode: .alone) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(await !player.log.contains("start 2"))
        await stop.open()
        #expect(await next.value)
        #expect(await player.log.last == "plays 2")
        #expect(await player.isSounding)
    }

    @Test func aPlayerThatDoesNotAnswerIsNotPlaying() async throws {
        let player = SlowPlayer(lookGate: Gate())
        let patient = patient(player)
        #expect(await patient.start(signature: signature, mode: .alone))
        #expect(await !patient.isPlaying)
    }
}

@Suite(.timeLimit(.minutes(1))) struct TrackerAccessTests {
    /// The app, which opens its stores behind a gate. Only the runs hold the tracker.
    private final class Host: Sendable {
        let sessions: FakeStudySessionStore
        let clock = FakeClock(now: nine)
        let player: any StudySoundPlayer
        private let gates: [Int: Gate]
        private let state = Mutex((asked: 0, last: Weak()))

        private struct Weak { weak var tracker: SessionTracker? }

        /// - Parameter gates: Which times of asking for the tracker wait, counted from 1.
        init(
            gates: [Int: Gate], open: [StudySession] = [],
            player: any StudySoundPlayer = FakeStudySoundPlayer()
        ) {
            let past = StudyApp.allCases.map {
                StudySession(
                    id: UUID(), app: $0, subjectID: math.id, subjectConfirmed: true, mode: .alone,
                    start: nine - 90_000, end: nine - 89_000, endConfirmed: true)
            }
            sessions = FakeStudySessionStore(sessions: past + open)
            self.gates = gates
            self.player = player
        }

        var asked: Int { state.withLock { $0.asked } }
        var isHeld: Bool { state.withLock { $0.last.tracker != nil } }

        func makeTracker() -> SessionTracker {
            let zero = ContinuousClock.now
            return SessionTracker(
                subjects: FakeSubjectStore(subjects: [math]), sessions: sessions, player: player,
                clock: clock,
                uptime: { [clock] in zero + .seconds(clock.now.timeIntervalSince(nine)) },
                calendar: Calendar(identifier: .gregorian))
        }
        /// - Parameter tracker: The one that the app keeps, or nil for a new one each time.
        func access(_ limit: Duration, tracker: SessionTracker? = nil) -> TrackerAccess {
            TrackerAccess(limit: limit) {
                let number = self.state.withLock {
                    $0.asked += 1
                    return $0.asked
                }
                await self.gates[number]?.pass()
                let given = tracker ?? self.makeTracker()
                self.state.withLock { $0.last.tracker = given }
                return given
            }
        }
        /// The sessions of the last hour and later.
        func recent() async throws -> [StudySession] {
            try await sessions.sessions(from: nine - 3600, to: .distantFuture)
        }
    }

    private static func open(_ app: StudyApp) -> StudySession {
        StudySession(
            id: UUID(), app: app, subjectID: math.id, subjectConfirmed: true, mode: .alone,
            start: nine - 600, end: nil, endConfirmed: false)
    }

    @Test func anAccessThatNeverAnswersHoldsUpNobodyForLong() async throws {
        let host = Host(gates: [1: Gate(), 2: Gate()])
        let tracker = host.makeTracker()
        let access = host.access(.milliseconds(300), tracker: tracker)
        let begun = ContinuousClock.now
        await #expect(throws: StudyIntentError.notStarted) { try await access.start(.googleDocs) }
        await #expect(throws: StudyIntentError.notStopped) { try await access.stop(.googleDocs) }
        #expect(ContinuousClock.now - begun < .seconds(10))
        #expect(try await host.recent().isEmpty)
        // The third time it answers.
        try await access.start(.quizlet)
        #expect(await tracker.player.isPlaying)
        try await access.stop(.quizlet)
        #expect(try await host.recent().map(\.app) == [.quizlet])
        #expect(try await host.recent().first?.end != nil)
    }

    @Test func aStartWhoseTrackerComesLateDoesNothing() async throws {
        let gate = Gate()
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [1: gate], player: player)
        let access = host.access(.milliseconds(200))
        await #expect(throws: StudyIntentError.notStarted) { try await access.start(.googleDocs) }
        await gate.open()
        try await Task.sleep(for: .milliseconds(200))
        #expect(host.asked == 1)
        try await until { !host.isHeld }
        #expect(player.calls.isEmpty)
        #expect(try await host.recent().isEmpty)
    }

    /// Its turn comes when its time is over already.
    @Test func aStartBehindASlowActionDoesNothing() async throws {
        let player = SlowPlayer(startGates: [1: Gate()])
        let host = Host(gates: [:], player: player)
        let access = host.access(.milliseconds(500), tracker: host.makeTracker())
        let slow = Task { try await access.start(.googleDocs) }
        try await until { await player.log.contains("start 1") }
        await #expect(throws: StudyIntentError.notStarted) { try await access.start(.quizlet) }
        // The first got the tracker in time, so it is no failure.
        try await slow.value
        try await access.stop(.googleDocs)
        #expect(try await host.recent().map(\.app) == [.googleDocs])
        #expect(await !player.log.contains("start 2"))
    }

    /// iOS hears that it failed, but the loop doesn't stay on.
    @Test func aStopBehindASlowActionIsStillDone() async throws {
        let player = SlowPlayer(startGates: [1: Gate()])
        let host = Host(gates: [:], player: player)
        let access = host.access(.milliseconds(500), tracker: host.makeTracker())
        let slow = Task { try await access.start(.googleDocs) }
        try await until { await player.log.contains("start 1") }
        await #expect(throws: StudyIntentError.notStopped) { try await access.stop(.googleDocs) }
        #expect(try await host.recent().first?.end == nil)
        try await slow.value
        try await until { try await host.recent().first?.end != nil }
        #expect(await !player.isSounding)
    }

    /// Paper's stop is the real end, but not when it comes late.
    @Test func aStopWhoseTrackerComesLateIsStillDone() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate], open: [Self.open(.paper)])
        let access = host.access(.milliseconds(200))
        await #expect(throws: StudyIntentError.notStopped) { try await access.stop(.paper) }
        #expect(try await host.recent().first?.end == nil)
        await gate.open()
        try await until { try await host.recent().first?.end != nil }
        #expect(try await host.recent().first?.endConfirmed == false)
        try await until { !host.isHeld }
    }

    @Test func aLateStopNeverEndsANewerSession() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate])
        let tracker = host.makeTracker()
        let access = host.access(.milliseconds(300), tracker: tracker)
        await #expect(throws: StudyIntentError.notStopped) { try await access.stop(.googleDocs) }
        try await access.start(.googleDocs)
        await gate.open()
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await host.recent().map(\.end) == [nil])
        #expect(await tracker.player.isPlaying)
        try await access.stop(.googleDocs)
        #expect(try await host.recent().first?.end != nil)
    }

    /// Both wait for the same opening, which takes too long.
    @Test func afterAStartAndAStopThatCameTooLateNothingPlays() async throws {
        let gate = Gate()
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [1: gate, 2: gate], player: player)
        let access = host.access(.milliseconds(300))
        let start = Task { try await access.start(.googleDocs) }
        try await until { host.asked == 1 }
        await #expect(throws: StudyIntentError.notStopped) { try await access.stop(.googleDocs) }
        await #expect(throws: StudyIntentError.notStarted) { try await start.value }
        // The stop asked too, after the start.
        try await until { host.asked == 2 }
        await gate.open()
        try await until { !player.calls.isEmpty }
        #expect(player.calls == [.stop])
        #expect(try await host.recent().isEmpty)
        try await until { !host.isHeld }
    }
}
