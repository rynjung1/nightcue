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

/// The planner may give less than the contract's 1,800 s, and a kept plan must not get more than that.
@Test func aKeptPlanKeepsThePlannersOwnCueTime() async throws {
    let night = Starts()
    night.planner.cueTime.withLock { $0 = 600 }
    try await night.start(0)
    try await night.end(cues: 12)
    #expect(try await night.start(1) == 1)
    #expect(await night.coordinator.plan?.maxCueTime == 480)
    try await night.end(cues: 12)
    // Counted from the planner's own again, not from what the start before had left.
    #expect(try await night.start(2) == 1)
    #expect(await night.coordinator.plan?.maxCueTime == 360)
}

/// The nap's plan knows nothing of the afternoon, so its cues don't bring it back.
@Test func theCuesOfAnEarlierSleepKeepNoPlan() async throws {
    let night = Starts()
    #expect(try await night.start(-17) == 1)
    try await night.end(cues: 6)
    try await night.study(-10)
    #expect(try await night.start(0) == 2)
    try await night.end(cues: 0)
    #expect(try await night.start(1) == 3)
    try await night.end(cues: 1)
    #expect(try await night.start(2) == 3)
}

/// The same within one sleep: a new plan that played nothing doesn't hand over to the one before it.
@Test func aPlanThatWasReplacedDoesNotComeBack() async throws {
    let night = Starts()
    #expect(try await night.start(0) == 1)
    try await night.end(cues: 6)
    try await night.study(0.5)
    #expect(try await night.start(1) == 2)
    try await night.end(cues: 0)
    #expect(try await night.start(1.5) == 3)
    #expect(await night.coordinator.plan?.maxCueTime == 1_740)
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

/// Only known from its record: a session that ended after lights-out is new.
@Test(arguments: [(-1.0, true), (0.5, false)])
func withoutAMemoryTheEndOfASessionDecides(_ hours: Double, _ isKept: Bool) async throws {
    let first = Starts()
    try await first.start(0)
    try await first.end(cues: 1)
    let second = Starts(nights: first.nights)
    second.planner.made.withLock { $0 = 10 }
    try await second.study(hours)
    #expect(try await second.start(1) == (isKept ? 1 : 11))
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
    #expect(night.memory.saves.withLock { $0 } == 1)
    #expect(try await night.start(11) == 1, "still the first sleep")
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

@Test func aRecordWithoutACueKeepsNoPlan() async throws {
    let first = Starts()
    try await first.start(0)
    try await first.end(cues: 0)
    let second = Starts(nights: first.nights)
    second.planner.made.withLock { $0 = 10 }
    #expect(try await second.start(1) == 11)
}

/// The earbuds may sit differently now: the level heard before says nothing.
@Test func aKeptPlanGetsTheNewCeiling() async throws {
    let night = Starts()
    try await night.start(0)
    try await night.end(cues: 1)
    var record = try #require(try await night.nights.nights(last: 1).first)
    record.plan.ceiling = DBFS(value: -20)
    try await night.nights.save(record)
    #expect(try await night.start(1) == 1)
    #expect(await night.coordinator.plan?.ceiling == ceiling)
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
