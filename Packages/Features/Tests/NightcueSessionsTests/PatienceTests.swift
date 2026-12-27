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

    var hasSomeone: Bool { !waiting.isEmpty }
    func pass() async {
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }
    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

/// Time that passes only when the test says so.
private final class ManualTime: Sendable {
    private struct State {
        var now = ContinuousClock.now
        var sleeping = 0
        var jump: (looks: Int, time: Duration)?
        var onNextLook: Duration?
    }
    private let state = Mutex(State())
    /// Whether a timer ends when its time has come. If not, it is as after iOS suspended the app:
    /// whatever else is ready goes first.
    private let timersEnd: Bool

    init(timersEnd: Bool = true) { self.timersEnd = timersEnd }

    var now: ContinuousClock.Instant { state.withLock { $0.now } }
    /// How many timers run now.
    var sleeping: Int { state.withLock { $0.sleeping } }
    func advance(by time: Duration) { state.withLock { $0.now += time } }
    /// Makes only the next look at the clock see another time, that much later or earlier.
    func shiftNextLook(by time: Duration) { state.withLock { $0.onNextLook = time } }
    var isShiftUsed: Bool { state.withLock { $0.onNextLook == nil } }
    /// Lets time pass right after the clock was read so many times more.
    func advance(afterLooks looks: Int, by time: Duration) {
        state.withLock { $0.jump = (looks, time) }
    }

    var clock: LimitClock {
        LimitClock(
            now: {
                self.state.withLock {
                    let now = $0.now + ($0.onNextLook ?? .zero)
                    $0.onNextLook = nil
                    if let jump = $0.jump {
                        if jump.looks == 1 { $0.now += jump.time }
                        $0.jump = jump.looks == 1 ? nil : (jump.looks - 1, jump.time)
                    }
                    return now
                }
            },
            sleep: { end in
                self.state.withLock { $0.sleeping += 1 }
                defer { self.state.withLock { $0.sleeping -= 1 } }
                try await self.sleep(until: end)
            })
    }
    /// The same time for a tracker. It counts neither as a look nor as a timer.
    var trackerClock: LimitClock {
        LimitClock(now: { self.now }, sleep: { try await self.sleep(until: $0) })
    }

    private func sleep(until end: ContinuousClock.Instant) async throws {
        while !timersEnd || now < end { try await Task.sleep(for: .milliseconds(1)) }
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
            log.append("look")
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

/// With the real limits, on a clock that the tests move.
@Suite(.timeLimit(.minutes(5))) struct PatientPlayerTests {
    private let time = ManualTime()

    /// Starts a loop that doesn't come back in time.
    private func startTooLate(_ patient: PatientPlayer, _ player: SlowPlayer) async throws {
        let start = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.contains("start 1") }
        time.advance(by: .seconds(7))
        #expect(await !start.value)
    }

    @Test func aStartThatTakesTooLongIsStoppedNowAndWhenItComes() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        try await startTooLate(PatientPlayer(player, clock: time.clock), player)
        #expect(await player.log == ["start 1", "stop", "silent"])
        await gate.open()
        try await until { await player.log.count == 6 }
        #expect(await player.log.suffix(3) == ["plays 1", "stop", "silent"])
    }

    /// The app was suspended, and the start comes back before the timer does.
    @Test func aStartIsTooLateAlsoIfTheTimerIsLater() async throws {
        let time = ManualTime(timersEnd: false)
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        let patient = PatientPlayer(player, clock: time.clock)
        let start = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.contains("start 1") }
        time.advance(by: .seconds(3600))
        await gate.open()
        #expect(await !start.value)
        #expect(await !player.isSounding)
    }

    @Test func aLateStartThatFailsNeedsNoStop() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate], lateFails: true)
        try await startTooLate(PatientPlayer(player, clock: time.clock), player)
        await gate.open()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await player.log == ["start 1", "stop", "silent"])
    }

    @Test func aLateStartLeavesANewerLoopAlone() async throws {
        let gate = Gate()
        let player = SlowPlayer(startGates: [1: gate])
        let patient = PatientPlayer(player, clock: time.clock)
        try await startTooLate(patient, player)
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
        let patient = PatientPlayer(player, clock: time.clock)
        try await startTooLate(patient, player)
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
        let patient = PatientPlayer(player, clock: time.clock)
        let first = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.contains("start 1") }
        time.advance(by: .seconds(7))
        // Its own stop is held too.
        try await until { await player.log.contains("stop") }
        time.advance(by: .seconds(2))
        #expect(await !first.value)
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

    /// The app is suspended while the next start waits for that stop.
    @Test func aStartThatWaitedTooLongForAStopPlaysNothing() async throws {
        let (late, stop) = (Gate(), Gate())
        let player = SlowPlayer(startGates: [1: late], stopGate: stop)
        let patient = PatientPlayer(player, clock: time.clock)
        let first = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.contains("start 1") }
        time.advance(by: .seconds(7))
        try await until { await player.log.contains("stop") }
        time.advance(by: .seconds(2))
        #expect(await !first.value)
        await late.open()
        try await until { await player.log.filter { $0 == "stop" }.count == 2 }
        // The next look at the clock is the one that sets the limit of the new start.
        time.advance(afterLooks: 1, by: .seconds(3600))
        let next = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.filter { $0 == "stop" }.count == 3 }
        await stop.open()
        #expect(await !next.value)
        #expect(await !player.log.contains("start 2"))
        #expect(await !player.isSounding)
    }

    /// The caller's own limit passes while the start waits for the stop of a late one.
    @Test func theLimitOfTheCallerIsAskedAfterTheWait() async throws {
        let (late, stop) = (Gate(), Gate())
        let player = SlowPlayer(startGates: [1: late], stopGate: stop)
        let patient = PatientPlayer(player, clock: time.clock)
        let first = Task { await patient.start(signature: signature, mode: .alone) }
        try await until { await player.log.contains("start 1") }
        time.advance(by: .seconds(7))
        try await until { await player.log.contains("stop") }
        time.advance(by: .seconds(2))
        #expect(await !first.value)
        await late.open()
        try await until { await player.log.filter { $0 == "stop" }.count == 2 }
        let isTooLate = Box(false)
        let next = Task {
            await patient.start(signature: signature, mode: .alone, unless: { isTooLate.value })
        }
        // Room for a look that comes too early. A machine too slow for it can only hide that.
        try await Task.sleep(for: .milliseconds(100))
        isTooLate.value = true
        await stop.open()
        #expect(await !next.value)
        #expect(await !player.log.contains("start 2"))
    }

    /// The app is suspended before the player is called, and nothing may be heard when it wakes.
    @Test func aStartThatIsSuspendedOnTheWayToThePlayerNeverGetsThere() async throws {
        // So the start only comes back once its own work is done.
        let time = ManualTime(timersEnd: false)
        let player = SlowPlayer()
        let patient = PatientPlayer(player, clock: time.clock)
        // The first look at the clock sets the limit.
        time.advance(afterLooks: 1, by: .seconds(3600))
        #expect(await !patient.start(signature: signature, mode: .alone))
        #expect(await player.log == ["stop", "silent"])
        // Without a delay it plays.
        #expect(await patient.start(signature: signature, mode: .alone))
    }

    @Test func aPlayerThatDoesNotAnswerIsNotPlaying() async throws {
        let player = SlowPlayer(lookGate: Gate())
        let patient = PatientPlayer(player, clock: time.clock)
        #expect(await patient.start(signature: signature, mode: .alone))
        let look = Task { await patient.isPlaying }
        for count in 1...2 {
            try await until { await player.log.filter { $0 == "look" }.count == count }
            time.advance(by: .seconds(1))
        }
        #expect(await !look.value)
    }

    /// The tracker's limits must not get shorter either.
    @Test func anAnswerJustInTimeIsNotAskedForAgain() async throws {
        let gate = Gate()
        let player = SlowPlayer(lookGate: gate)
        let patient = PatientPlayer(player, clock: time.clock)
        #expect(await patient.start(signature: signature, mode: .alone))
        let look = Task { await patient.isPlaying }
        try await until { await gate.hasSomeone }
        time.advance(by: .milliseconds(999))
        // Room for a timer that ends too early. A machine too slow for it can only hide a fault.
        try await Task.sleep(for: .milliseconds(100))
        await gate.open()
        #expect(await look.value)
        #expect(await player.log.filter { $0 == "look" }.count == 1)
    }

    @Test func aStopGets2Seconds() async throws {
        let player = SlowPlayer(stopGate: Gate())
        let patient = PatientPlayer(player, clock: time.clock)
        let isOver = Box(false)
        let stop = Task {
            await patient.stop()
            isOver.value = true
        }
        try await until { await player.log.contains("stop") && time.sleeping == 1 }
        time.advance(by: .milliseconds(1999))
        // Room for a wrong end, as above.
        try await Task.sleep(for: .milliseconds(100))
        #expect(!isOver.value)
        time.advance(by: .milliseconds(1))
        await stop.value
    }

    @Test func oneAnswerThatComesTooLateIsAskedForAgain() async throws {
        let gate = Gate()
        let player = SlowPlayer(lookGate: gate)
        let patient = PatientPlayer(player, clock: time.clock)
        #expect(await patient.start(signature: signature, mode: .alone))
        let look = Task { await patient.isPlaying }
        try await until { await player.log.contains("look") }
        time.advance(by: .seconds(1))
        try await until { await player.log.filter { $0 == "look" }.count == 2 }
        await gate.open()
        #expect(await look.value)
    }

    /// The clock that the app uses. No limit passes while the uptime stands still.
    @Test func aTimerThatWakesEarlyWaitsOn() async throws {
        let time = ManualTime()
        let clock = LimitClock(uptime: { time.now })
        let end = time.now + .milliseconds(20)
        let isOver = Box(false)
        let timer = Task {
            try await clock.sleep(end)
            isOver.value = true
        }
        // Room for a wrong end. A machine too slow for it can only hide a fault.
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isOver.value)
        time.advance(by: .milliseconds(20))
        try await timer.value
    }
}

/// With the real limit, on a clock that the tests move. The tracker itself keeps to the real time.
@Suite(.timeLimit(.minutes(5))) struct TrackerAccessTests {
    private static let limit: Duration = .seconds(30)
    private let time = ManualTime()

    /// The app, which opens its stores behind a gate. Only the runs hold the tracker.
    private final class Host: Sendable {
        let sessions: FakeStudySessionStore
        let clock = FakeClock(now: nine)
        let subjects: SlowSubjects
        let player: any StudySoundPlayer
        private let gates: [Int: Gate]
        private let state = Mutex((asked: 0, given: 0, last: Weak()))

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
            subjects = SlowSubjects(store: FakeSubjectStore(subjects: [math]), clock: clock)
            self.gates = gates
            self.player = player
        }

        var asked: Int { state.withLock { $0.asked } }
        var given: Int { state.withLock { $0.given } }
        var isHeld: Bool { state.withLock { $0.last.tracker != nil } }

        /// - Parameter time: The one of the access.
        func makeTracker(_ time: ManualTime) -> SessionTracker {
            SessionTracker(
                subjects: subjects, sessions: sessions, player: player, clock: clock,
                limits: time.trackerClock, calendar: Calendar(identifier: .gregorian),
                sleep: untilCancelled)
        }
        /// - Parameters:
        ///   - tracker: The one that the app keeps, or nil for a new one each time.
        ///   - whenGiven: Runs just before the tracker is given.
        func access(
            _ time: ManualTime, tracker: SessionTracker? = nil,
            whenGiven: @escaping @Sendable () -> Void = {}
        ) -> TrackerAccess {
            TrackerAccess(limit: TrackerAccessTests.limit, clock: time.clock) {
                let number = self.state.withLock {
                    $0.asked += 1
                    return $0.asked
                }
                await self.gates[number]?.pass()
                let given = tracker ?? self.makeTracker(time)
                self.state.withLock {
                    $0.last.tracker = given
                    $0.given += 1
                }
                whenGiven()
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

    /// Runs an action that asks for the tracker, and lets its time pass before it gets one.
    private func runTooLate(
        _ host: Host, failsWith error: StudyIntentError,
        _ action: @escaping @Sendable () async throws -> Void
    ) async throws {
        let before = host.asked
        let run = Task { try await action() }
        try await until { host.asked > before }
        time.advance(by: Self.limit)
        await #expect(throws: error) { try await run.value }
    }

    @Test func anAccessThatNeverAnswersHoldsUpNobodyForLong() async throws {
        let host = Host(gates: [1: Gate(), 2: Gate()])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        try await runTooLate(host, failsWith: .notStarted) { try await access.start(.googleDocs) }
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        #expect(try await host.recent().isEmpty)
        // The third time it answers.
        try await access.start(.quizlet)
        #expect(await tracker.player.isPlaying)
        try await access.stop(.quizlet)
        #expect(try await host.recent().map(\.app) == [.quizlet])
        #expect(try await host.recent().first?.end != nil)
    }

    /// A button in the app hears why, and its stop is done all the same.
    @Test func aButtonThatWaitsTooLongSaysSo() async throws {
        let gate = Gate()
        let host = Host(gates: [1: Gate(), 2: gate])
        let tracker = host.makeTracker(time)
        try await tracker.start(app: .googleDocs, mode: .alone)
        time.advance(by: .seconds(1))
        let access = host.access(time, tracker: tracker)
        let start = Task { try await access.start(app: .quizlet, mode: .alone) }
        try await until { host.asked == 1 }
        time.advance(by: Self.limit)
        await #expect(throws: TrackerAccessError.tooLate) { try await start.value }
        let stop = Task { try await access.stop(app: nil) }
        try await until { host.asked == 2 }
        time.advance(by: Self.limit)
        await #expect(throws: TrackerAccessError.tooLate) { try await stop.value }
        #expect(await tracker.player.isPlaying)
        await gate.open()
        try await until { try await host.recent().first?.end != nil }
        #expect(try await host.recent().map(\.app) == [.googleDocs])
        #expect(await !tracker.player.isPlaying)
    }

    @Test func aStartWhoseTrackerComesLateDoesNothing() async throws {
        let gate = Gate()
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [1: gate], player: player)
        let access = host.access(time)
        try await runTooLate(host, failsWith: .notStarted) { try await access.start(.googleDocs) }
        await gate.open()
        try await until { host.given == 1 && !host.isHeld }
        #expect(player.calls.isEmpty)
        #expect(try await host.recent().isEmpty)
    }

    /// The app was suspended, and the tracker comes before the timer ends.
    @Test func theClockDecidesWhetherAnActionIsInTime() async throws {
        let time = ManualTime(timersEnd: false)
        let (first, second) = (Gate(), Gate())
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [1: first, 2: second], open: [Self.open(.paper)], player: player)
        let access = host.access(time, tracker: host.makeTracker(time))
        let start = Task { try await access.start(.googleDocs) }
        try await until { host.asked == 1 }
        time.advance(by: .seconds(3600))
        await first.open()
        await #expect(throws: StudyIntentError.notStarted) { try await start.value }
        #expect(player.calls.isEmpty)
        #expect(try await host.recent().map(\.app) == [.paper])

        let stop = Task { try await access.stop(.paper) }
        try await until { host.asked == 2 }
        time.advance(by: .seconds(3600))
        await second.open()
        await #expect(throws: StudyIntentError.notStopped) { try await stop.value }
        try await until { try await host.recent().first?.end != nil }
        #expect(try await host.recent().first?.endConfirmed == false)
    }

    /// The same between the tracker's coming and its use.
    @Test(arguments: [false, true]) func theClockIsReadAgainBeforeTheTrackerIsUsed(
        isStop: Bool
    ) async throws {
        let time = ManualTime(timersEnd: false)
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [:], open: [Self.open(.paper)], player: player)
        let access = host.access(time) { time.advance(afterLooks: 1, by: .seconds(3600)) }
        if isStop {
            // Whether iOS hears of it no longer matters: it is done.
            try? await access.stop(.paper)
            try await until { try await host.recent().first?.end != nil }
            #expect(try await host.recent().first?.endConfirmed == false)
        } else {
            await #expect(throws: StudyIntentError.notStarted) {
                try await access.start(.googleDocs)
            }
            #expect(player.calls.isEmpty)
            #expect(try await host.recent().map(\.app) == [.paper])
        }
    }

    /// The app is suspended on the way from the access to the tracker, after the access has found all in
    /// time. The tracker counts from the arrival.
    @Test(arguments: [false, true]) func theTimeOnTheWayToTheTrackerCounts(isStop: Bool)
        async throws
    {
        let time = ManualTime(timersEnd: false)
        let player = FakeStudySoundPlayer()
        let host = Host(gates: [:], open: [Self.open(.paper)], player: player)
        // One look when the tracker comes, and one before it is used.
        let access = host.access(time, tracker: host.makeTracker(time)) {
            time.advance(afterLooks: 2, by: .seconds(60))
        }
        if isStop {
            try await access.stop(.paper)
            let paper = try await host.recent().first
            #expect(paper?.end != nil && paper?.endConfirmed == false)
        } else {
            // A session it is all the same, but a silent one.
            try await access.start(.googleDocs)
            #expect(try await host.recent().contains { $0.app == .googleDocs })
            #expect(!player.calls.contains { if case .start = $0 { true } else { false } })
        }
    }

    /// The access found the stop in time, but then it waits for its turn in the tracker.
    @Test(arguments: [false, true]) func aStopThatGetsLateInTheTrackerSparesOnlyANewerSession(
        isNewer: Bool
    ) async throws {
        let time = ManualTime(timersEnd: false)
        let (opening, turn) = (Gate(), Gate())
        let host = Host(gates: [1: opening])
        let tracker = host.makeTracker(time)
        // One look when the tracker comes, and one before it is used.
        let access = host.access(time, tracker: tracker) {
            time.advance(afterLooks: 2, by: .seconds(60))
        }
        if !isNewer {
            try await tracker.start(app: .googleDocs, mode: .alone)
            time.advance(by: .seconds(1))
        }
        let stop = Task { try await access.stop(app: .googleDocs) }
        try await until { host.asked == 1 }
        if isNewer {
            time.advance(by: .seconds(1))
            try await tracker.start(app: .googleDocs, mode: .alone)
        }
        // Another call has the turn while the time passes.
        host.subjects.gate.value = turn
        let other = Task { try? await tracker.confirm(subject: UUID(), for: UUID()) }
        try await until { await turn.hasSomeone }
        let before = time.now
        await opening.open()
        try await until { time.now >= before + .seconds(60) }
        await turn.open()
        await other.value
        // No error: the access had it in time.
        try await stop.value
        let session = try #require(try await host.recent().first)
        #expect((session.end == nil) == isNewer)
        #expect(!session.endConfirmed)
        #expect(await tracker.player.isPlaying == isNewer)
    }

    /// Starts a session whose player hangs, and runs another action behind it until its time is over.
    private func runBehindSlowStart(
        _ access: TrackerAccess, _ player: SlowPlayer, failsWith error: StudyIntentError,
        _ action: @escaping @Sendable () async throws -> Void
    ) async throws -> Task<Void, any Error> {
        let slow = Task { try await access.start(.googleDocs) }
        // Only the timer of the action itself is left, as the tracker is there.
        try await until { await player.log.contains("start 1") && time.sleeping == 1 }
        let run = Task { try await action() }
        try await until { time.sleeping == 2 }
        time.advance(by: Self.limit)
        await #expect(throws: error) { try await run.value }
        return slow
    }

    /// Its turn comes when its time is over already.
    @Test func aStartBehindASlowActionDoesNothing() async throws {
        let player = SlowPlayer(startGates: [1: Gate()])
        let host = Host(gates: [:], player: player)
        let access = host.access(time, tracker: host.makeTracker(time))
        let slow = try await runBehindSlowStart(access, player, failsWith: .notStarted) {
            try await access.start(.quizlet)
        }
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
        let access = host.access(time, tracker: host.makeTracker(time))
        let slow = try await runBehindSlowStart(access, player, failsWith: .notStopped) {
            try await access.stop(.googleDocs)
        }
        try await slow.value
        try await until { try await host.recent().first?.end != nil }
        #expect(await !player.isSounding)
    }

    /// Paper's stop is the real end, but not when it comes late.
    @Test func aStopWhoseTrackerComesLateIsStillDone() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate], open: [Self.open(.paper)])
        // Kept by the app.
        let access = host.access(time, tracker: host.makeTracker(time))
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.paper) }
        #expect(try await host.recent().first?.end == nil)
        await gate.open()
        try await until { try await host.recent().first?.end != nil }
        #expect(try await host.recent().first?.endConfirmed == false)
    }

    /// After "Delete everything", while another action holds up the line.
    @Test func aLateStopThatWaitsDoesNotKeepTheTracker() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate, 2: Gate()], open: [Self.open(.paper)])
        let access = host.access(time)
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.paper) }
        let start = Task { try await access.start(.googleDocs) }
        try await until { host.asked == 2 }
        await gate.open()
        // Only the stop could still hold it.
        try await until { host.given == 1 && !host.isHeld }
        time.advance(by: Self.limit)
        await #expect(throws: StudyIntentError.notStarted) { try await start.value }
        #expect(try await host.recent().map(\.end) == [nil])
    }

    /// Started by a button in the app, not through the access.
    @Test func aLateStopNeverEndsANewerSessionOfAButton() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        try await tracker.start(app: .googleDocs, mode: .overMusic)
        await gate.open()
        try await until { host.given == 1 }
        // Room for a wrong stop, as above.
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await host.recent().map(\.end) == [nil])
        #expect(await tracker.player.isPlaying)
    }

    /// The session began before the stop, but the user went on with it after that.
    @Test func aLateStopLeavesASessionAloneThatWasContinued() async throws {
        let (first, second) = (Gate(), Gate())
        let host = Host(gates: [1: first, 2: second])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        let session = try await tracker.start(app: .googleDocs, mode: .overMusic)
        time.advance(by: .seconds(60))
        host.clock.advance(by: 60)
        try await tracker.stop(app: .googleDocs)
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        host.clock.advance(by: 30)
        let continued = try await tracker.start(app: .googleDocs, mode: .overMusic)
        #expect(continued.id == session.id)
        await first.open()
        try await until { host.given == 1 }
        // Room for a wrong stop, as above.
        try await Task.sleep(for: .milliseconds(200))
        #expect(await tracker.player.isPlaying)

        // One that comes after it ends it, also if it is late.
        time.advance(by: .seconds(1))
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        #expect(await tracker.player.isPlaying)
        await second.open()
        try await until { await !tracker.player.isPlaying }
        try await until { try await host.recent().map { $0.end != nil } == [true] }
    }

    /// Also one that was asked for at the same instant: when in doubt, stop.
    @Test(arguments: [0, 1]) func aLateStopEndsAnOlderSessionOfAButton(seconds: Int) async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        try await tracker.start(app: .googleDocs, mode: .overMusic)
        time.advance(by: .seconds(seconds))
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        #expect(await tracker.player.isPlaying)
        await gate.open()
        try await until { try await host.recent().first?.end != nil }
        #expect(await !tracker.player.isPlaying)
    }

    /// The start came first, but got the tracker only after the stop had arrived.
    @Test func aLateStopEndsASessionWhoseStartWaited() async throws {
        let (first, second) = (Gate(), Gate())
        let host = Host(gates: [1: first, 2: second])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        let start = Task { try await access.start(.googleDocs) }
        try await until { host.asked == 1 && time.sleeping == 2 }
        time.advance(by: .seconds(1))
        let stop = Task { try await access.stop(.googleDocs) }
        try await until { time.sleeping == 3 }
        time.advance(by: .seconds(10))
        await first.open()
        try await start.value
        #expect(await tracker.player.isPlaying)
        try await until { host.asked == 2 }
        time.advance(by: Self.limit)
        await #expect(throws: StudyIntentError.notStopped) { try await stop.value }
        await second.open()
        try await until { try await host.recent().first?.end != nil }
        #expect(await !tracker.player.isPlaying)
    }

    /// A start and a stop of the same moment. The start has the first place in the line, but the later
    /// time, by so many milliseconds.
    @Test(arguments: [1, 999], [false, true]) func atTheSameMomentThePlaceDecides(
        milliseconds: Int, isLate: Bool
    ) async throws {
        let (first, second) = (Gate(), Gate())
        let host = Host(gates: [1: first, 2: second])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        time.shiftNextLook(by: .milliseconds(milliseconds))
        let start = Task { try await access.start(.googleDocs) }
        try await until { host.asked == 1 && time.sleeping == 2 }
        #expect(time.isShiftUsed)
        let stop = Task { try await access.stop(.googleDocs) }
        try await until { time.sleeping == 3 }
        await first.open()
        try await start.value
        #expect(await tracker.player.isPlaying)
        try await until { host.asked == 2 }
        if isLate {
            time.advance(by: Self.limit)
            await #expect(throws: StudyIntentError.notStopped) { try await stop.value }
        }
        await second.open()
        if !isLate { try await stop.value }
        try await until { try await host.recent().first?.end != nil }
        #expect(try await host.recent().count == 1)
        #expect(await !tracker.player.isPlaying)
    }

    /// The other way round: the stop has the first place and the later time.
    @Test func aStartBehindAStopOfTheSameMomentGoesOn() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        time.shiftNextLook(by: .milliseconds(500))
        let stop = Task { try await access.stop(.googleDocs) }
        try await until { host.asked == 1 && time.sleeping == 2 }
        #expect(time.isShiftUsed)
        let start = Task { try await access.start(.googleDocs) }
        try await until { time.sleeping == 3 }
        await gate.open()
        try await stop.value
        try await start.value
        #expect(try await host.recent().map(\.end) == [nil])
        #expect(await tracker.player.isPlaying)
    }

    /// iOS suspended the app between the time of the stop and its place, and a start came first. That
    /// is a newer session, so the late stop leaves it alone.
    @Test func aLateStopSparesAStartThatIsReallyNewer() async throws {
        let time = ManualTime(timersEnd: false)
        let host = Host(gates: [:])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        try await access.start(.googleDocs)
        time.shiftNextLook(by: .seconds(-3600))
        // Whether iOS hears that it failed doesn't matter here.
        try? await access.stop(.googleDocs)
        try await until { host.given == 2 }
        // Room for a wrong stop, as above.
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await host.recent().map(\.end) == [nil])
        #expect(await tracker.player.isPlaying)
    }

    /// The line runs one step at a time, so there the second look would wait for the first.
    @Test(.serialized, arguments: [false, true]) func theTimeIsReadBeforeTheLine(
        isStop: Bool
    ) async throws {
        let looks = Mutex(0)
        let second = DispatchSemaphore(value: 0)
        let access = TrackerAccess(
            limit: Self.limit,
            clock: LimitClock(
                now: {
                    let number = looks.withLock {
                        $0 += 1
                        return $0
                    }
                    if number == 2 { second.signal() }
                    // Only a look on the line waits that long.
                    if number == 1, second.wait(timeout: .now() + 120) == .timedOut {
                        Issue.record("The second look waited for the first")
                    }
                    return .now
                }, sleep: { _ in try await untilCancelled(.zero) })
        ) { throw Refused() }
        let threads = OwnThreads()
        let calls = (1...2).map { _ in
            Task(executorPreference: threads) {
                if isStop {
                    try await access.stop(app: nil)
                } else {
                    try await access.start(app: .googleDocs, mode: .alone)
                }
            }
        }
        for call in calls { await #expect(throws: Refused.self) { try await call.value } }
    }

    @Test func aLateStopNeverEndsANewerSession() async throws {
        let gate = Gate()
        let host = Host(gates: [1: gate])
        let tracker = host.makeTracker(time)
        let access = host.access(time, tracker: tracker)
        try await runTooLate(host, failsWith: .notStopped) { try await access.stop(.googleDocs) }
        try await access.start(.googleDocs)
        await gate.open()
        try await until { host.given == 2 }
        // Room for a wrong stop. A machine too slow for it can only hide a fault.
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
        let access = host.access(time)
        let start = Task { try await access.start(.googleDocs) }
        // One timer for the action and one for the tracker.
        try await until { host.asked == 1 && time.sleeping == 2 }
        let stop = Task { try await access.stop(.googleDocs) }
        try await until { time.sleeping == 3 }
        time.advance(by: Self.limit)
        await #expect(throws: StudyIntentError.notStarted) { try await start.value }
        await #expect(throws: StudyIntentError.notStopped) { try await stop.value }
        // The stop asks too, after the start.
        try await until { host.asked == 2 }
        await gate.open()
        try await until { !player.calls.isEmpty }
        #expect(player.calls == [.stop])
        #expect(try await host.recent().isEmpty)
        try await until { !host.isHeld }
    }
}

/// Runs tasks that block, so that they take no thread from those of the other tests.
private final class OwnThreads: TaskExecutor {
    private let queue = DispatchQueue(label: "OwnThreads", attributes: .concurrent)

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

/// A value that the test can change.
private final class Box<Value: Sendable>: Sendable {
    private let state: Mutex<Value>

    init(_ value: Value) { state = Mutex(value) }
    var value: Value {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
}

/// Subjects that take 60 seconds to be read, if the test says so.
private struct SlowSubjects: SubjectStore {
    let store: FakeSubjectStore
    let clock: FakeClock
    let isSlow = Box(false)
    /// Whoever reads the subjects waits here, if there is one.
    let gate = Box<Gate?>(nil)

    func all() async throws -> [Subject] {
        if isSlow.value { clock.advance(by: 60) }
        await gate.value?.pass()
        return try await store.all()
    }
    func save(_ subject: Subject) async throws { try await store.save(subject) }
    func delete(_ id: SubjectID) async throws { try await store.delete(id) }
    func deleteAll() async throws { try await store.deleteAll() }
}

@Suite(.timeLimit(.minutes(5))) struct HeldUpAnswerTests {
    private let player = FakeStudySoundPlayer()
    private let biology = Subject(
        id: UUID(), name: "Another", signatureID: SignatureID(rawValue: "sig-b"), studyApps: [],
        schedule: [])
    private let subjects: SlowSubjects
    private let tracker: SessionTracker
    private let clock = FakeClock(now: nine)
    /// How often the tracker has read its clock that can't be set.
    private let looks = Box(0)

    init() {
        let (clock, looks) = (clock, looks)
        subjects = SlowSubjects(
            store: FakeSubjectStore(subjects: [math, biology]), clock: clock)
        let zero = ContinuousClock.now
        tracker = SessionTracker(
            subjects: subjects, sessions: FakeStudySessionStore(), player: player, clock: clock,
            uptime: {
                // The time first: whoever sees the count may let time pass at once.
                let now = zero + .seconds(clock.now.timeIntervalSince(nine))
                looks.value += 1
                return now
            },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    /// The app is suspended while the answer waits behind another call.
    @Test func anAnswerThatWaitedInTheQueueStartsNoSound() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        let gate = Gate()
        subjects.gate.value = gate
        let other = Task { try? await tracker.confirm(subject: UUID(), for: UUID()) }
        try await until { await gate.hasSomeone }
        let before = looks.value
        let answer = Task { try await tracker.confirm(subject: math.id, for: session.id) }
        // It has to look at the clock before its turn. If it doesn't, the time limit fails this.
        try await until { looks.value > before }
        clock.advance(by: 60)
        await gate.open()
        await other.value
        try await answer.value
        #expect(player.playing == nil)
        // Given again without a delay, it does.
        try await tracker.confirm(subject: math.id, for: session.id)
        #expect(player.playing == math.signatureID)
    }

    @Test func theAnswerIsSavedButStartsNoSound() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        subjects.isSlow.value = true
        try await tracker.confirm(subject: math.id, for: session.id)
        #expect(player.playing == nil)
        // Given again without a delay, it does.
        subjects.isSlow.value = false
        try await tracker.confirm(subject: math.id, for: session.id)
        #expect(player.playing == math.signatureID)
    }

    /// The sound of the old subject is wrong in any case.
    @Test func anotherSubjectStopsTheOldLoop() async throws {
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        try await tracker.confirm(subject: math.id, for: session.id)
        #expect(player.playing == math.signatureID)
        subjects.isSlow.value = true
        try await tracker.confirm(subject: biology.id, for: session.id)
        #expect(player.playing == nil)
        #expect(player.calls.last == .stop)
    }
}

private struct Looks {
    var count = 0
    var suspendsAfter = Int.max
}

/// Notes at each start how often the clock was read before it.
private struct NotingPlayer: StudySoundPlayer {
    let player = FakeStudySoundPlayer()
    let looks: Box<Looks>
    let starts = Box<[Int]>([])

    var isPlaying: Bool { get async { await player.isPlaying } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        starts.value.append(looks.value.count)
        try await player.start(signature: signature, mode: mode)
    }
    func stop() async { await player.stop() }
}

/// iOS suspends the app for a minute right after the tracker has looked at the clock for the nth time.
@Suite(.timeLimit(.minutes(5))) struct SuspendedOnTheWayTests {
    private let player: NotingPlayer
    private let looks = Box(Looks())

    init() { player = NotingPlayer(looks: looks) }

    private func tracker(_ sessions: FakeStudySessionStore) -> SessionTracker {
        let (looks, zero) = (looks, ContinuousClock.now)
        return SessionTracker(
            subjects: FakeSubjectStore(subjects: [math]), sessions: sessions, player: player,
            clock: FakeClock(now: nine),
            // Its timers never end and never look, so that the looks can be counted.
            limits: LimitClock(
                now: {
                    let isLater = looks.value.count >= looks.value.suspendsAfter
                    looks.value.count += 1
                    return zero + .seconds(isLater ? 60 : 0)
                },
                sleep: { _ in try await Task.sleep(for: .seconds(3600)) }),
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    /// Runs the call with a suspension after each of its looks up to the player. Only after the last
    /// one, right before the player, does the sound start, and then it is stopped.
    private func suspendAfterEachLook(
        _ prepare: () async throws -> @Sendable () async throws -> Void
    ) async throws {
        looks.value.suspendsAfter = .max
        let call = try await prepare()
        let before = (looks: looks.value.count, starts: player.starts.value.count)
        try await call()
        #expect(player.starts.value.count == before.starts + 1)
        #expect(player.player.playing == math.signatureID)
        let used = try #require(player.starts.value.last) - before.looks
        #expect(used > 1)
        for number in 1...used {
            looks.value.suspendsAfter = .max
            let call = try await prepare()
            let startsBefore = player.starts.value.count
            looks.value.suspendsAfter = looks.value.count + number
            try await call()
            let starts = player.starts.value.count - startsBefore
            #expect(starts == (number == used ? 1 : 0), "after look \(number)")
            #expect(player.player.playing == nil, "after look \(number)")
        }
    }

    @Test func aStart() async throws {
        try await suspendAfterEachLook {
            let past = StudySession(
                id: UUID(), app: .googleDocs, subjectID: math.id, subjectConfirmed: true,
                mode: .alone, start: nine - 90_000, end: nine - 89_000, endConfirmed: true)
            let tracker = tracker(FakeStudySessionStore(sessions: [past]))
            return { try await tracker.start(app: .googleDocs, mode: .alone) }
        }
    }

    @Test func anAnswer() async throws {
        try await suspendAfterEachLook {
            let tracker = tracker(FakeStudySessionStore())
            let session = try await tracker.start(app: .googleDocs, mode: .alone)
            return { try await tracker.confirm(subject: math.id, for: session.id) }
        }
    }
}

/// A player during whose stop the app is suspended.
private struct SuspendingPlayer: StudySoundPlayer {
    let clock: FakeClock
    let time: TimeInterval

    var isPlaying: Bool { get async { false } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {}
    func stop() async { clock.advance(by: time) }
}

@Suite(.timeLimit(.minutes(5))) struct HeldUpStopTests {
    /// Paper's stop is the real end, also of a session from before this start of the app, but only if
    /// it comes at once.
    @Test(arguments: [(0.0, true), (60, false)]) func aLeftoverIsConfirmedOnlyInTime(
        time: TimeInterval, isConfirmed: Bool
    ) async throws {
        let clock = FakeClock(now: nine)
        let left = StudySession(
            id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone,
            start: nine - 600, end: nil, endConfirmed: false)
        let sessions = FakeStudySessionStore(sessions: [left])
        let zero = ContinuousClock.now
        let tracker = SessionTracker(
            subjects: FakeSubjectStore(), sessions: sessions,
            player: SuspendingPlayer(clock: clock, time: time), clock: clock,
            uptime: { zero + .seconds(clock.now.timeIntervalSince(nine)) },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
        try await tracker.stop(app: .paper)
        let after = try await sessions.sessions(from: .distantPast, to: .distantFuture)
        #expect(after.map(\.endConfirmed) == [isConfirmed])
        // Unconfirmed it ends at its start, as nobody saw it go on.
        #expect(after.map(\.end) == [isConfirmed ? nine : left.start])
    }
}
