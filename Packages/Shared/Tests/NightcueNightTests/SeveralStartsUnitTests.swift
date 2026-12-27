import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Several starts of one night, with a planner whose plans can be told apart.

private let sigA = SignatureID(rawValue: "sig-01")
private let ceiling = DBFS(value: -40)
private let ten = Date(timeIntervalSince1970: 1_749_592_800)  // 2025-06-10, 22:00 UTC
private let hour = 3_600.0

/// Numbers its plans in `cueWindow`, and gives each the cue time that the test set.
private final class NumberedPlanner: NightPlanning {
    let made = Mutex(0)
    let cueTime = Mutex<TimeInterval>(1_800)
    /// The sessions it was given last.
    let sessions = Mutex<[StudySession]>([])

    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) -> NightPlan {
        self.sessions.withLock { $0 = sessions }
        let number = made.withLock {
            $0 += 1
            return $0
        }
        return NightPlan(
            night: night, cued: [], uncuedControl: nil, isAdaptationNight: false,
            controlSignature: sigA, cueWindow: Double(number)...10_800, cueInterval: 10,
            maxCueTime: cueTime.withLock { $0 }, ceiling: ceiling)
    }
}

private final class Memory: Sendable {
    let sleep: Mutex<SleepStart?>
    let isFull = Mutex(false)
    let saves = Mutex(0)
    init(_ sleep: SleepStart? = nil) { self.sleep = Mutex(sleep) }
    func save(_ new: SleepStart) throws {
        saves.withLock { $0 += 1 }
        if isFull.withLock({ $0 }) { throw CocoaError(.fileWriteOutOfSpace) }
        sleep.withLock { $0 = new }
    }
}

private final class ZoneBox: Sendable {
    let value = Mutex(TimeZone.gmt)
}

private final class Starts: Sendable {
    let clock = FakeClock(now: ten)
    let engine = FakeNightAudioEngine()
    let planner = NumberedPlanner()
    let sessions = FakeStudySessionStore()
    let nights: FakeNightLogStore
    let memory: Memory
    let zone: ZoneBox
    let coordinator: NightCoordinator

    init(memory: Memory = Memory(), nights: FakeNightLogStore = FakeNightLogStore()) {
        self.memory = memory
        self.nights = nights
        let zone = ZoneBox()
        self.zone = zone
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: FakeStudySoundPlayer(), microphoneIsAllowed: { true },
            studyData: StudyData(
                settle: {},
                usableSessions: { [sessions] in try await sessions.sessions(from: $0, to: $1) },
                subjects: FakeSubjectStore(), nights: nights),
            planner: planner, maxCueTime: { 1_800 }, clock: clock,
            sleepMemory: SleepMemory(
                load: { memory.sleep.withLock { $0 } }, save: { try memory.save($0) }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) },
            calendar: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone.value.withLock { $0 }
                return calendar
            })
    }

    /// Starts `hours` after 22:00, and returns the number of the plan.
    @discardableResult
    func start(_ hours: Double) async throws -> Int {
        clock.set(ten + hours * hour)
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
        return Int(try #require(await coordinator.plan).cueWindow.lowerBound)
    }

    /// Ends the night, and saves its record as the running night will: a plan enters it with its first cue.
    func end(cues: Int) async throws {
        var record = try #require(await coordinator.record)
        let plan = try #require(await coordinator.plan)
        await coordinator.endNight()
        if cues > 0 { record.plan = plan }
        for _ in 0..<cues {
            record.cues.append(
                CueEvent(
                    time: clock.now + 1_800, signatureID: sigA, level: DBFS(value: -50), pDeep: 0.9)
            )
        }
        record.stops += [.stirring, .userEnded]
        try await nights.save(record)
    }

    func study(_ hours: Double) async throws {
        let session = try await sessions.begin(app: .paper, mode: .alone, at: ten + hours * hour)
        try await sessions.finish(session.id, at: session.start + 600, confirmed: true)
    }
}

/// Saving the memory failed in the evening, and then the app was closed: it only remembers the night before.
@Test func aRecordNewerThanTheMemoryStandsForTheSleep() async throws {
    let first = Starts()
    try await first.start(-24)
    try await first.end(cues: 1)
    first.memory.isFull.withLock { $0 = true }
    try await first.start(0)
    #expect(await first.coordinator.isNightRunning)
    let evening = await first.coordinator.plan?.night
    try await first.end(cues: 6)

    let second = Starts(memory: first.memory, nights: first.nights)
    // 04:30, in the next study day.
    try await second.start(6.5)
    #expect(await second.coordinator.plan?.night == evening)
    #expect(await second.coordinator.plan?.maxCueTime == 1_740)
}

@Test func aClockSetBackBeginsAnotherSleep() async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 1)
    #expect(try await night.start(-1) == 2)
    #expect(night.memory.sleep.withLock { $0?.start } == ten - hour)
    // The record of that study day goes on all the same.
    #expect(await night.coordinator.record?.cues.count == 1)
}

@Test func aFailedStartLeavesTheMemoryAlone() async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 1)
    let before = night.memory.sleep.withLock { $0 }
    night.engine.failNext(with: CocoaError(.featureUnsupported))
    await #expect(throws: CocoaError.self) { try await night.start(14) }
    #expect(night.memory.sleep.withLock { $0 } == before)
    #expect(night.memory.saves.withLock { $0 } == 2, "a start and its end")
    // Still the first sleep, and not the one that failed at 12:00.
    try await night.start(11)
    var open = before
    open?.openNight = ten + 11 * hour
    #expect(night.memory.sleep.withLock { $0 } == open)
}

/// Other stops tell what happened. Only the earlier end is none any more.
@Test func onlyTheEarlierEndLeavesTheRecord() async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 1)
    try await night.start(1)
    #expect(await night.coordinator.record?.stops == [.stirring])
    #expect(await night.coordinator.record?.lightsOut == ten)
    await night.coordinator.endNight()
    #expect(await night.coordinator.record == nil)
}

/// A damaged record must not add cue time.
@Test(arguments: [TimeInterval.nan, -10]) func aBadIntervalLeavesNoCueTime(
    _ interval: TimeInterval
) async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 6)
    var record = try #require(try await night.nights.nights(last: 1).first)
    record.plan.cueInterval = interval
    try await night.nights.save(record)
    try await night.start(1)
    #expect(await night.coordinator.plan?.maxCueTime == 0)
    #expect(await night.coordinator.isNightRunning)
}

/// Planned again at 04:00, the sleep is still as old as its first start.
@Test func planningAgainMakesTheSleepNoLonger() async throws {
    let night = Starts()
    try await night.start(0)
    let first = await night.coordinator.plan?.night
    try await night.end(cues: 0)
    try await night.start(6)
    #expect(await night.coordinator.plan?.night == first)
    try await night.end(cues: 0)
    try await night.start(13)
    #expect(await night.coordinator.plan?.night == first.map { $0 + 24 * hour })
}

/// After 04:00, and after a flight in which 22:00 became 07:00 of the next day.
@Test(arguments: ["later", "flight"])
func theSameSleepReadsTheDayItBeganIn(_ change: String) async throws {
    let night = Starts()
    try await night.study(-5)
    try await night.start(0)
    try await night.end(cues: 0)
    if change == "flight" {
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        night.zone.value.withLock { $0 = tokyo }
    }
    night.planner.sessions.withLock { $0 = [] }
    #expect(try await night.start(change == "later" ? 6.5 : 1) == 2)
    #expect(night.planner.sessions.withLock { $0.count } == 1)
}

@Test func moreCuesThanTheCueTimeLeaveNone() async throws {
    let night = Starts()
    night.planner.cueTime.withLock { $0 = 100 }
    try await night.start(0)
    try await night.end(cues: 12)
    try await night.start(1)
    #expect(await night.coordinator.plan?.maxCueTime == 0)
}

/// The report shows the plan that played, so a new one enters the record only with its first cue.
@Test func aNewPlanIsNotInTheRecordYet() async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 1)
    try await night.study(0.5)
    #expect(try await night.start(1) == 2)
    #expect(await night.coordinator.record?.plan.cueWindow.lowerBound == 1)
}

/// An evening without cues leaves the morning's lights-out in the record. Then only the memory knows that
/// 04:30 belongs to that evening.
@Test func aClosedAppRemembersAnEveningWithoutCues() async throws {
    let first = Starts()
    try await first.start(-17)
    try await first.end(cues: 6)
    try await first.start(0)
    let evening = await first.coordinator.plan?.night
    try await first.end(cues: 0)
    let second = Starts(memory: first.memory, nights: first.nights)
    try await second.start(6.5)
    #expect(await second.coordinator.plan?.night == evening)
    #expect(await second.coordinator.plan?.maxCueTime == 1_740)
}

/// The planner may give less than the contract's 1,800 s. Each start counts from that again, not from what
/// the start before had left.
@Test func everyStartCountsFromThePlannersOwnCueTime() async throws {
    let night = Starts()
    night.planner.cueTime.withLock { $0 = 600 }
    for left in [600.0, 480, 360] {
        try await night.start((600 - left) / 120)
        #expect(await night.coordinator.plan?.maxCueTime == left)
        try await night.end(cues: 12)
    }
}

/// Only known from its record: the same 12 hours, and the same end of a nap at 18:00.
@Test(arguments: [
    (0.0, 11.9, true), (0, 12, false), (-9.5, -4.1, true), (-9.5, -4, false), (-4, 3, true),
])
func aSleepKnownOnlyFromItsRecordEndsTheSameWay(
    _ first: Double, _ later: Double, _ goesOn: Bool
) async throws {
    let before = Starts()
    try await before.start(first)
    try await before.end(cues: 1)
    let after = Starts(nights: before.nights)
    try await after.start(later)
    let start = after.memory.sleep.withLock { $0?.start }
    #expect(start == ten + (goesOn ? first : later) * hour)
}

/// A remembered start that is no number is as good as none.
@Test func aDamagedMemoryIsIgnored() async throws {
    let first = Starts()
    try await first.start(0)
    try await first.end(cues: 1)
    let nan = Date(timeIntervalSince1970: .nan)
    let second = Starts(memory: Memory(SleepStart(night: ten, start: nan)), nights: first.nights)
    try await second.start(6.5)
    #expect(await second.coordinator.plan?.night == ten - 4 * hour)
}

/// A nap at 12:30, a start at 21:00 that failed, and one at 04:30: no sleep began at 21:00.
@Test func aStartThatFailedBeganNoSleep() async throws {
    let night = Starts()
    try await night.start(-9.5)
    let nap = try #require(await night.coordinator.plan?.night)
    try await night.end(cues: 1)
    night.engine.failNext(with: CocoaError(.featureUnsupported))
    await #expect(throws: CocoaError.self) { try await night.start(-1) }
    try await night.start(6.5)
    #expect(await night.coordinator.plan?.night == nap + 24 * hour)
}

/// After travel, one study day can hold two records. The latest one goes on.
@Test func theLatestRecordOfTheDayGoesOn() async throws {
    let before = Starts()
    try await before.start(-17)
    let plan = try #require(await before.coordinator.plan)
    await before.coordinator.endNight()
    for (date, cues) in [(ten - 10 * hour, 1), (ten - 4 * hour, 2)] {
        var own = plan
        own.night = date
        let cue = CueEvent(time: date, signatureID: sigA, level: DBFS(value: -50), pDeep: 0.9)
        try await before.nights.save(
            NightSummary(
                plan: own, lightsOut: ten - 17 * hour, sleepOnset: nil,
                cues: Array(repeating: cue, count: cues), stops: [], healthStages: []))
    }
    let after = Starts(nights: before.nights)
    try await after.start(0)
    #expect(await after.coordinator.plan?.night == ten - 4 * hour)
    #expect(await after.coordinator.plan?.maxCueTime == 1_780)
}

/// Only known from its record, at home: the calendar decides, also when the clocks change. This study day has
/// only 23 hours, and what was studied at 04:30 belongs to the next one.
@Test func aSleepOnAShortDayReadsOnlyThatDay() async throws {
    let before = Starts()
    let night = Starts(nights: before.nights)
    let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
    before.zone.value.withLock { $0 = berlin }
    night.zone.value.withLock { $0 = berlin }
    // 2025-03-29, 23:00 in Berlin; at 02:00 the clocks go to 03:00.
    let evening = Date(timeIntervalSince1970: 1_743_285_600)
    let hours = evening.timeIntervalSince(ten) / hour
    try await night.study(hours - 1)
    try await before.start(hours)
    try await before.end(cues: 1)
    try await night.study(hours + 4.5)
    try await night.start(hours + 6)
    #expect(night.planner.sessions.withLock { $0.map(\.start) } == [evening - hour])
}

/// Without a day in the right order, what is remembered of the sleep still counts, and its `night` gives the
/// day. The next start then finds a whole memory.
@Test(arguments: [nil, ten + 6 * hour, ten - 18 * hour, Date(timeIntervalSince1970: .nan)])
func aMemoryWithoutItsDayUsesTheNight(_ dayStart: Date?) async throws {
    let sleep = SleepStart(
        night: ten - 4 * hour, start: ten, dayStart: dayStart, dayEnd: ten - 18 * hour)
    let night = Starts(memory: Memory(sleep))
    try await night.study(-5)
    try await night.start(6.5)
    #expect(night.planner.sessions.withLock { $0.count } == 1)
    let whole = SleepStart(
        night: sleep.night, start: ten, dayStart: ten - 18 * hour, dayEnd: ten + 6 * hour,
        openNight: ten + 6.5 * hour,
        // Its record isn't there.
        removedNight: sleep.night)
    #expect(night.memory.sleep.withLock { $0 } == whole)
}

/// What an older version saved has no day.
@Test func aSleepIsReadBackAsItWasSaved() throws {
    let whole = SleepStart(night: ten, start: ten + 1, dayStart: ten - 2, dayEnd: ten + 3)
    let decoder = JSONDecoder()
    #expect(try decoder.decode(SleepStart.self, from: JSONEncoder().encode(whole)) == whole)
    let old = Data(#"{"night": 1000, "start": 2000}"#.utf8)
    let read = try decoder.decode(SleepStart.self, from: old)
    #expect(read.dayStart == nil && read.dayEnd == nil)
}

/// Only known from its record, after a flight: the day keeps the hours of the place where the night began.
/// In Vancouver it is 17:00 then, and in Tokyo 05:00.
@Test(arguments: [("Asia/Tokyo", 7.0), ("America/Vancouver", 2)])
func aRecordKeepsItsDayAfterAFlight(_ zone: String, _ restart: Double) async throws {
    let before = Starts()
    try await before.start(0)
    try await before.end(cues: 1)
    let after = Starts(nights: before.nights)
    let place = try #require(TimeZone(identifier: zone))
    after.zone.value.withLock { $0 = place }
    // 03:59, 04:00, and the same on the next morning.
    let minute = 1.0 / 60
    for time in [-18 - minute, -18, 6 - minute, 6] { try await after.study(time) }
    try await after.start(restart)
    let read = after.planner.sessions.withLock { $0.map(\.start) }
    #expect(read == [ten - 18 * hour, ten + (6 - minute) * hour])
}

/// After a nap and a flight east, 18:00 of the nap's zone is 23:00 here. A restart later in the same evening
/// still belongs to the sleep that began at 18:00 or 22:00.
@Test(arguments: [18.0, 22])
func bedtimeAfterAFlightEastIsOneSleep(_ bedtime: Double) async throws {
    let night = Starts()
    let toronto = try #require(TimeZone(identifier: "America/Toronto"))
    let london = try #require(TimeZone(identifier: "Europe/London"))
    night.zone.value.withLock { $0 = toronto }
    // 11:00 in Toronto is 16:00 in London, and 22:00 UTC is 23:00 there.
    try await night.start(-7)
    try await night.end(cues: 1)
    night.zone.value.withLock { $0 = london }
    try await night.start(bedtime - 23)
    let began = ten + (bedtime - 23) * hour
    #expect(night.memory.sleep.withLock { $0?.start } == began)
    try await night.end(cues: 1)
    try await night.start(0.5)
    #expect(night.memory.sleep.withLock { $0?.start } == began)
}
