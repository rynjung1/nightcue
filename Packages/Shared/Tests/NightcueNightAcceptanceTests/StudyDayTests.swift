import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 9b. What a night is planned from: the usable sessions of its study day, 04:00 to 04:00.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
let math = Subject(
    id: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(), name: "A",
    signatureID: sigA, studyApps: [], schedule: [])

struct Unreadable: Error {}

/// What the test changes while the coordinator runs.
struct Setting: Sendable {
    var sessions: [StudySession] = []
    var settleFailures = 0
    var steps: [String] = []
    var ranges: [ClosedRange<Date>] = []
    var maxCueTime: TimeInterval = 1_800
    var zone = "America/Toronto"
    var sleep: SleepStart?
    var memoryFails = false
    var estimates: [Date: SleepEstimate] = [:]
    var controller: (@Sendable (NightPlan) -> any CueControlling)?
    var saveFailures = 0
    /// How many estimates and events the controller was given.
    var handled = 0
}

/// Tells the test when the controller was asked.
private struct Watched: CueControlling {
    var base: any CueControlling
    let handled: @Sendable () -> Void
    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        defer { handled() }
        return base.handle(estimate)
    }
    mutating func handle(_ event: AudioEvent) -> [CueAction] {
        defer { handled() }
        return base.handle(event)
    }
}

final class DayBench: Sendable {
    let setting = Mutex(Setting())
    let clock: FakeClock
    let engine = FakeNightAudioEngine()
    let check: FakeHearingCheck
    let player = FakeStudySoundPlayer()
    let subjects = FakeSubjectStore(subjects: [math])
    let nights: FakeNightLogStore
    let planner: FakeNightPlanner
    let coordinator: NightCoordinator

    init(
        _ now: Date, nights saved: [NightSummary] = [], plannedCueTime: TimeInterval = 1_800,
        planner real: (any NightPlanning)? = nil, holdPlay: Hold? = nil,
        holdAfterPlay: Hold? = nil, holdSave: Hold? = nil,
        holdMicrophone: Hold? = nil, wait: (@Sendable (Duration) async throws -> Void)? = nil,
        extraTime: (@Sendable () -> @Sendable () -> Void)? = nil,
        studySound: (any StudySoundPlayer)? = nil
    ) {
        clock = FakeClock(now: now)
        nights = FakeNightLogStore(nights: saved)
        planner = FakeNightPlanner(plan: samplePlan(night: now, maxCueTime: plannedCueTime))
        check = FakeHearingCheck(levelWhenHeard: ceiling, engine: engine)
        let bench = Weak()
        let begin = ContinuousClock.now
        coordinator = NightCoordinator(
            engine: SlowEngine(base: engine, hold: holdPlay, holdAfter: holdAfterPlay),
            hearingCheck: check, studySound: studySound ?? player,
            microphoneIsAllowed: {
                await holdMicrophone?.wait()
                return true
            },
            studyData: StudyData(
                settle: { try await bench.value?.settle() },
                usableSessions: { try await bench.value?.sessions(from: $0, to: $1) ?? [] },
                subjects: subjects,
                nights: SlowStore(base: nights, hold: holdSave) {
                    try bench.value?.beforeSaving()
                }),
            planner: real ?? planner,
            maxCueTime: { bench.value?.setting.withLock { $0.maxCueTime } ?? 0 }, clock: clock,
            sleepMemory: SleepMemory(
                load: { try bench.value?.loadSleep() }, save: { try bench.value?.saveSleep($0) }),
            sleepSignal: FakeSleepSignalSource { sample in
                bench.value?.setting.withLock { $0.estimates[sample.time] }
            },
            makeController: { plan in
                Watched(
                    base: bench.value?.setting.withLock { $0.controller }?(plan)
                        ?? FakeCueController(plan: plan),
                    handled: { bench.value?.setting.withLock { $0.handled += 1 } })
            },
            calendar: { bench.value?.calendar ?? Calendar(identifier: .gregorian) },
            now: { [clock] in begin + .seconds(clock.now.timeIntervalSince(now)) },
            wait: wait, extraTime: extraTime)
        bench.set(self)
    }

    var calendar: Calendar { sampleCalendar(setting.withLock { $0.zone }) }

    private func settle() async throws {
        let refused: Bool
        do {
            try await coordinator.studySound.start(signature: sigA, mode: .alone)
            await coordinator.studySound.stop()
            refused = false
        } catch { refused = true }
        try setting.withLock {
            $0.steps.append(refused ? "settle" : "settle, but the study sound can start")
            guard $0.settleFailures == 0 else {
                $0.settleFailures -= 1
                throw Unreadable()
            }
        }
    }

    private func sessions(from: Date, to: Date) async throws -> [StudySession] {
        setting.withLock {
            $0.steps.append("read")
            $0.ranges.append(from...to)
            return $0.sessions
        }
    }

    private func beforeSaving() throws {
        try setting.withLock {
            guard $0.saveFailures == 0 else {
                $0.saveFailures -= 1
                throw Unreadable()
            }
        }
    }

    func loadSleep() throws -> SleepStart? {
        try setting.withLock {
            if $0.memoryFails { throw Unreadable() }
            return $0.sleep
        }
    }
    func saveSleep(_ sleep: SleepStart) throws {
        try setting.withLock {
            if $0.memoryFails { throw Unreadable() }
            $0.sleep = sleep
        }
    }

    func hearIt() async throws {
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
    }

    func start() async throws {
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
    }

    func startAfterACheck() async throws {
        try await coordinator.prepare()
        try await hearIt()
        try await start()
    }

    /// What the planner was given last.
    func planned() throws -> (
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) {
        guard
            case .plan(let night, let sessions, let subjects, let history, let ceiling)? =
                planner.calls.last
        else { throw Unreadable() }
        return (night, sessions, subjects, history, ceiling)
    }
}

/// Lets the closures of a bench reach it, though they are made first.
private final class Weak: Sendable {
    private let bench = Mutex<DayBench?>(nil)
    var value: DayBench? { bench.withLock { $0 } }
    func set(_ new: DayBench) { bench.withLock { $0 = new } }
}

func sampleCalendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
    return calendar
}

func samplePlan(night: Date, maxCueTime: TimeInterval = 1_800) -> NightPlan {
    NightPlan(
        night: night, cued: [], uncuedControl: nil, isAdaptationNight: false,
        controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: maxCueTime,
        ceiling: ceiling)
}

func at(_ time: String, _ zone: String = "America/Toronto") throws -> Date {
    let parts = time.split { "-T:".contains($0) }.compactMap { Int($0) }
    try #require(parts.count == 5)
    return try #require(
        sampleCalendar(zone).date(
            from: DateComponents(
                year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4])))
}

func session(_ start: String, minutes: Double = 60, confirmed: Bool = true) throws
    -> StudySession
{
    let start = try at(start)
    return StudySession(
        id: UUID(), app: .paper, subjectID: math.id, subjectConfirmed: true, mode: .alone,
        start: start, end: start + minutes * 60, endConfirmed: confirmed)
}

/// Made-up days of 2025. The clocks change on 9 March and 2 November, at 02:00.
@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        ("2025-06-10T22:00", "2025-06-10", "2025-06-11"),
        ("2025-06-11T00:30", "2025-06-10", "2025-06-11"),
        ("2025-06-11T03:59", "2025-06-10", "2025-06-11"),
        ("2025-06-11T04:00", "2025-06-11", "2025-06-12"),
        ("2025-06-11T12:30", "2025-06-11", "2025-06-12"),
        ("2025-03-08T22:00", "2025-03-08", "2025-03-09"),
        ("2025-03-09T03:30", "2025-03-08", "2025-03-09"),
        ("2025-03-09T22:00", "2025-03-09", "2025-03-10"),
        ("2025-11-01T22:00", "2025-11-01", "2025-11-02"),
        ("2025-11-02T03:30", "2025-11-01", "2025-11-02"),
        ("2025-11-02T22:00", "2025-11-02", "2025-11-03"),
        ("2025-12-31T23:30", "2025-12-31", "2026-01-01"),
    ])
func theStudyDayRunsFromFourToFour(_ now: String, _ day: String, _ next: String) async throws {
    let bench = DayBench(try at(now))
    try await bench.startAfterACheck()
    let ranges = bench.setting.withLock { $0.ranges }
    #expect(!ranges.isEmpty)
    let expected = try at(day + "T04:00")...at(next + "T04:00")
    #expect(ranges.allSatisfy { $0 == expected })
    #expect(try bench.planned().night == at(day + "T18:00"), "one date for each study day")
}

@Test(.timeLimit(.minutes(1))) func theStudyDayFollowsTheTimeZoneOfTheStart() async throws {
    let bench = DayBench(try at("2025-06-10T23:00"))
    // 05:00 the next morning in Berlin.
    bench.setting.withLock { $0.zone = "Europe/Berlin" }
    try await bench.startAfterACheck()
    #expect(try bench.planned().night == at("2025-06-11T18:00", "Europe/Berlin"))
}

@Test(.timeLimit(.minutes(1))) func theNightIsPlannedFromEverythingThatCounts() async throws {
    let old = NightSummary(
        plan: samplePlan(night: try at("2025-06-09T18:00")), lightsOut: try at("2025-06-09T23:00"),
        sleepOnset: nil, cues: [], stops: [.userEnded], healthStages: [])
    let bench = DayBench(try at("2025-06-10T22:00"), nights: [old])
    let good = try [session("2025-06-10T04:00"), session("2025-06-10T21:00")]
    var running = try session("2025-06-10T21:30")
    running.end = nil
    let others = try [
        session("2025-06-10T10:00", confirmed: false), running, session("2025-06-10T03:59"),
        session("2025-06-11T04:00"),
    ]
    bench.setting.withLock { $0.sessions = good + others }
    #expect(await bench.coordinator.plan == nil)
    try await bench.startAfterACheck()

    let planned = try bench.planned()
    #expect(planned.sessions == good, "only confirmed sessions of this study day")
    #expect(planned.subjects == [math])
    #expect(planned.history.map(\.plan.night) == [old.plan.night])
    #expect(planned.ceiling == ceiling)
    #expect(await bench.coordinator.plan?.night == planned.night)
    #expect(await bench.coordinator.plan?.ceiling == ceiling)
    let enough = bench.nights.calls.allSatisfy {
        if case .nights(let count) = $0 { count >= 365 } else { true }
    }
    #expect(enough, "the planner needs a year of nights")
    await bench.coordinator.endNight()
    #expect(await bench.coordinator.plan == nil)
}

/// Ryan answers when a session ended while Start Night is open.
@Test(.timeLimit(.minutes(1))) func anAnswerGivenDuringStartNightCounts() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.coordinator.prepare()
    let answered = try session("2025-06-10T20:00")
    bench.setting.withLock { $0.sessions = [answered] }
    try await bench.hearIt()
    try await bench.start()
    #expect(try bench.planned().sessions == [answered])
}

@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        (1_800, 900, 900), (1_800, 3_600, 1_800), (1_800, 0, 0), (1_800, -5, 0),
        (1_800, .nan, 0), (1_800, .infinity, 1_800), (600, 900, 600),
    ] as [(TimeInterval, TimeInterval, TimeInterval)])
func theSettingOnlyLowersTheCueTime(
    _ planned: TimeInterval, _ wanted: TimeInterval, _ expected: TimeInterval
) async throws {
    let bench = DayBench(try at("2025-06-10T22:00"), plannedCueTime: planned)
    bench.setting.withLock { $0.maxCueTime = wanted }
    try await bench.startAfterACheck()
    #expect(await bench.coordinator.plan?.maxCueTime == expected)
}

@Test(.timeLimit(.minutes(1))) func sessionsAreSettledFirstAndInSilence() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.coordinator.prepare()
    #expect(bench.setting.withLock { $0.steps } == ["settle", "read"])
    try await bench.hearIt()
    try await bench.start()
    await bench.coordinator.endNight()
    let settled = bench.setting.withLock { $0.steps.filter { $0.hasPrefix("settle") } }
    #expect(settled == ["settle"], "once is enough if it worked")
}

/// The tracker keeps an end that couldn't be saved, and saves it by itself. A second `settle()` after the
/// night could end a session that began meanwhile.
@Test(.timeLimit(.minutes(1)), arguments: ["end", "leave"])
func settlingThatFailsDoesNotStopTheNight(_ way: String) async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    bench.setting.withLock { $0.settleFailures = 1 }
    try await bench.coordinator.prepare()
    if way == "end" {
        try await bench.hearIt()
        try await bench.start()
        #expect(await bench.coordinator.isNightRunning)
        await bench.coordinator.endNight()
    } else {
        await bench.coordinator.leave()
    }
    #expect(bench.setting.withLock { $0.steps.filter { $0 == "settle" } }.count == 1)
    try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    #expect(bench.player.playing == sigA)
}

/// With full storage, or before the first unlock, reading can throw. It is never taken for "nothing".
@Test(.timeLimit(.minutes(1)), arguments: ["sessions", "subjects", "nights"])
func withoutReadableDataThereIsNoNight(_ part: String) async throws {
    let bench = FailingBench(part)
    bench.isFailing = true
    await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
        try await bench.coordinator.prepare()
    }
    // Start Night is closed again.
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
        try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    }
    try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)

    bench.isFailing = false
    try await bench.coordinator.prepare()
    try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    _ = try await bench.coordinator.hearingCheck.heard()
    bench.isFailing = true
    await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
        try await bench.coordinator.startNight(noiseLevel: DBFS(value: -50))
    }
    #expect(bench.engine.ceiling == nil)
    #expect(bench.planner.calls.isEmpty)
    #expect(await !bench.coordinator.isNightRunning)

    // The level wasn't used, so another tap is enough.
    bench.isFailing = false
    try await bench.coordinator.startNight(noiseLevel: DBFS(value: -50))
    #expect(await bench.coordinator.isNightRunning)
}

private final class Switch: Sendable {
    let isOn = Mutex(false)
}

/// One part of the data can't be read while the test says so.
private final class FailingBench: Sendable {
    private let failing = Switch()
    var isFailing: Bool {
        get { failing.isOn.withLock { $0 } }
        set { failing.isOn.withLock { $0 = newValue } }
    }
    let engine = FakeNightAudioEngine()
    let planner = FakeNightPlanner(plan: samplePlan(night: .distantPast))
    let coordinator: NightCoordinator

    init(_ part: String) {
        let failing = failing
        // Stands still, so that a slow machine can't make a study start wait too long.
        let begin = ContinuousClock.now
        @Sendable func fail(_ name: String) throws {
            if name == part, failing.isOn.withLock({ $0 }) { throw Unreadable() }
        }
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: FakeStudySoundPlayer(), microphoneIsAllowed: { true },
            studyData: StudyData(
                settle: {},
                usableSessions: { _, _ in
                    try fail("sessions")
                    return []
                },
                subjects: FailingSubjects { try fail("subjects") },
                nights: FailingNights { try fail("nights") }),
            planner: planner, maxCueTime: { 1_800 },
            clock: FakeClock(now: Date(timeIntervalSince1970: 1_750_000_000)),
            sleepMemory: SleepMemory(load: { nil }, save: { _ in }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) }, now: { begin })
    }
}

private struct FailingSubjects: SubjectStore {
    let check: @Sendable () throws -> Void
    func all() async throws -> [Subject] {
        try check()
        return []
    }
    func save(_ subject: Subject) async throws {}
    func delete(_ id: SubjectID) async throws {}
    func deleteAll() async throws {}
}

private struct FailingNights: NightLogStore {
    let check: @Sendable () throws -> Void
    func save(_ summary: NightSummary) async throws {}
    func nights(last count: Int) async throws -> [NightSummary] {
        try check()
        return []
    }
    func deleteAll() async throws {}
}

/// The fake store, whose `save` can fail or be held halfway.
private struct SlowStore: NightLogStore {
    let base: FakeNightLogStore
    let hold: Hold?
    let beforeSaving: @Sendable () throws -> Void
    func save(_ summary: NightSummary) async throws {
        try beforeSaving()
        await hold?.wait()
        try await base.save(summary)
    }
    func nights(last count: Int) async throws -> [NightSummary] {
        try await base.nights(last: count)
    }
    func deleteAll() async throws { try await base.deleteAll() }
}

/// The fake engine, whose `play` can be held before it sounds, or after.
private struct SlowEngine: NightAudioEngine {
    let base: FakeNightAudioEngine
    let hold: Hold?
    let holdAfter: Hold?
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
    }
    func play(signature: SignatureID, level: DBFS) async throws {
        await hold?.wait()
        try await base.play(signature: signature, level: level)
        await holdAfter?.wait()
    }
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        try await base.lowerCeiling(byDecibels: decibels)
    }
    func stopCues() async { await base.stopCues() }
    func endNight() async { await base.endNight() }
    func events() -> AsyncStream<AudioEvent> { base.events() }
    func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
}
