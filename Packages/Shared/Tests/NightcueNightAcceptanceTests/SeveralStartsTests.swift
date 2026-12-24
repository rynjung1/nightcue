import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Testing

// Task 9d. Several starts in a day: the same sleep goes on, or another sleep begins, and the cue time is
// counted once for all of them.

private let sigA = SignatureID(rawValue: "sig-01")

extension DayBench {
    /// Moves to `time`, and starts a night there.
    fileprivate func start(at time: String) async throws {
        clock.set(try at(time))
        try await startAfterACheck()
    }

    /// Ends the night and saves its record with new cues, as the running night will do.
    fileprivate func end(cues: Int) async throws {
        var record = try #require(await coordinator.record)
        let plan = try #require(await coordinator.plan)
        await coordinator.endNight()
        if cues > 0 { record.plan = plan }
        for number in 0..<cues {
            record.cues.append(
                CueEvent(
                    time: clock.now + 1_800 + Double(number) * plan.cueInterval, signatureID: sigA,
                    level: DBFS(value: -50), pDeep: 0.9))
        }
        record.stops.append(.userEnded)
        try await nights.save(record)
    }

    fileprivate var cueTime: TimeInterval? { get async { await coordinator.plan?.maxCueTime } }
    fileprivate var day: Date? { get async { await coordinator.plan?.night } }
}

/// The brief's example: two sleeps in one study day, and 30 minutes of cues for all four starts.
@Test(.timeLimit(.minutes(1))) func fourStartsShareOneRecordAndOneCueTime() async throws {
    let night = try at("2025-06-10T18:00")
    let bench = DayBench(try at("2025-06-10T05:00"))
    try await bench.start(at: "2025-06-10T05:00")
    #expect(await bench.cueTime == 1_800)
    try await bench.end(cues: 60)

    try await bench.start(at: "2025-06-10T22:00")
    #expect(await bench.day == night)
    #expect(await bench.cueTime == 1_200)
    let evening = try #require(await bench.coordinator.record)
    #expect(evening.cues.count == 60, "the morning's cues stay")
    #expect(evening.lightsOut == (try at("2025-06-10T05:00")), "until the evening plays a cue")
    #expect(!evening.stops.contains(.userEnded))
    try await bench.end(cues: 0)

    try await bench.start(at: "2025-06-11T03:00")
    #expect(await bench.cueTime == 1_200)
    try await bench.end(cues: 30)

    // After 04:00, but within 12 hours of 22:00: still that sleep.
    try await bench.start(at: "2025-06-11T04:30")
    #expect(await bench.day == night)
    #expect(await bench.cueTime == 900)
    try await bench.end(cues: 90)
    #expect(try await bench.nights.nights(last: 9).count == 1)
    #expect(try await bench.nights.nights(last: 9).first?.cues.count == 180)

    try await bench.start(at: "2025-06-11T05:00")
    #expect(await bench.cueTime == 0, "the cue time is used up")
    #expect(await bench.coordinator.isNightRunning)
}

@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        ("2025-06-11T09:59", true), ("2025-06-11T10:00", false), ("2025-06-11T22:00", false),
    ])
func aSleepLastsTwelveHoursFromItsFirstStart(_ later: String, _ isSame: Bool) async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.start(at: "2025-06-10T22:00")
    try await bench.end(cues: 6)
    // A start in between doesn't make the sleep any longer.
    try await bench.start(at: "2025-06-11T03:00")
    try await bench.end(cues: 6)
    try await bench.start(at: later)
    #expect(try await bench.day == at(isSame ? "2025-06-10T18:00" : "2025-06-11T18:00"))
    #expect(await bench.cueTime == (isSame ? 1_680 : 1_800))
}

/// Also when the app was closed in between: what it knows of the sleep comes from outside.
@Test(.timeLimit(.minutes(1)), arguments: ["remembered", "from the record", "unreadable"])
func anAppThatWasClosedGoesOnWithTheSleep(_ memory: String) async throws {
    let first = DayBench(try at("2025-06-10T22:00"))
    try await first.start(at: "2025-06-10T22:00")
    try await first.end(cues: 60)

    let second = DayBench(
        try at("2025-06-11T04:30"), nights: try await first.nights.nights(last: 1))
    let sleep = first.setting.withLock { $0.sleep }
    #expect(sleep?.start == (try at("2025-06-10T22:00")))
    second.setting.withLock {
        $0.sleep = memory == "remembered" ? sleep : nil
        $0.memoryFails = memory == "unreadable"
    }
    try await second.start(at: "2025-06-11T04:30")
    #expect(try await second.day == at("2025-06-10T18:00"))
    #expect(await second.cueTime == 1_200)
}

/// The planner gives the same plan for the same data, so asking it at every start is never wrong.
@Test(.timeLimit(.minutes(1))) func everyStartIsPlannedFromTheDataAsItIsNow() async throws {
    let bench = DayBench(try at("2025-06-10T12:30"))
    var morning = try session("2025-06-10T09:00")
    bench.setting.withLock { [morning] in $0.sessions = [morning] }
    try await bench.start(at: "2025-06-10T12:30")
    try await bench.end(cues: 12)
    #expect(try bench.planned().sessions == [morning])

    // Ryan studies again, and corrects the guess for the morning.
    morning.subjectID = UUID()
    let now = [morning, try session("2025-06-10T15:00")]
    bench.setting.withLock { $0.sessions = now }
    for time in ["2025-06-10T23:00", "2025-06-11T01:00", "2025-06-11T04:30"] {
        try await bench.start(at: time)
        #expect(try bench.planned().sessions == now)
        #expect(await bench.cueTime == 1_680)
        let record = try #require(await bench.coordinator.record)
        #expect(record.lightsOut == (try at("2025-06-10T12:30")))
        #expect(record.cues.count == 12)
        try await bench.end(cues: 0)
    }
    #expect(bench.planner.calls.count == 4)
}

@Test(.timeLimit(.minutes(1))) func aLaterStartNeverGetsMoreThanTheSettingAllows() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.start(at: "2025-06-10T22:00")
    try await bench.end(cues: 60)
    bench.setting.withLock { $0.maxCueTime = 900 }
    try await bench.start(at: "2025-06-11T01:00")
    #expect(await bench.cueTime == 300)
    #expect(await bench.coordinator.plan?.ceiling == DBFS(value: -40), "the new check's level")
}

/// A start that fails is no start: the sleep before it goes on.
@Test(.timeLimit(.minutes(1))) func aFailedStartIsNotRemembered() async throws {
    struct Broken: Error {}
    let bench = DayBench(try at("2025-06-10T20:00"))
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    bench.engine.failNext(with: Broken())
    await #expect(throws: Broken.self) { try await bench.start() }
    #expect(bench.setting.withLock { $0.sleep } == nil)
    #expect(await bench.coordinator.record == nil)
}

/// Travel or a changed clock must not split a night, or give one a new date.
@Test(.timeLimit(.minutes(1))) func aNewTimeZoneKeepsTheNightsDate() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.start(at: "2025-06-10T22:00")
    try await bench.end(cues: 6)
    bench.setting.withLock { $0.zone = "Europe/Berlin" }
    try await bench.start(at: "2025-06-11T02:00")
    #expect(try await bench.day == at("2025-06-10T18:00"))
}

// MARK: Round 2: travel, a nap before the night, and answers that change a subject

/// 09:00 in Toronto is 06:00 in Vancouver: the nap and the evening lie in one study day there.
@Test(.timeLimit(.minutes(1))) func aNapBeforeAFlightCountsForTheEvening() async throws {
    let bench = DayBench(try at("2025-06-10T09:00"))
    try await bench.start(at: "2025-06-10T09:00")
    try await bench.end(cues: 60)
    bench.setting.withLock { $0.zone = "America/Vancouver" }
    bench.clock.set(try at("2025-06-10T22:00", "America/Vancouver"))
    try await bench.startAfterACheck()
    #expect(await bench.cueTime == 1_200)
    #expect(try await bench.day == at("2025-06-10T18:00"), "the record keeps its date")
    try await bench.end(cues: 6)
    #expect(try await bench.nights.nights(last: 9).count == 1)
}

/// The next evening in another zone is a night of its own.
@Test(.timeLimit(.minutes(1)), arguments: ["Europe/Berlin", "America/Vancouver"])
func theEveningAfterAFlightIsANewNight(_ zone: String) async throws {
    let bench = DayBench(try at("2025-06-10T23:00"))
    try await bench.start(at: "2025-06-10T23:00")
    try await bench.end(cues: 60)
    bench.setting.withLock { $0.zone = zone }
    bench.clock.set(try at("2025-06-11T22:30", zone))
    try await bench.startAfterACheck()
    #expect(await bench.cueTime == 1_800)
    #expect(try await bench.day == at("2025-06-11T18:00", zone))
}

/// At 18:00 the evening begins: a sleep from then on isn't the nap's, and its 12 hours are its own.
@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        ("2025-06-10T12:30", "2025-06-10T23:00"), ("2025-06-10T16:00", "2025-06-10T23:00"),
        ("2025-06-10T17:59", "2025-06-10T18:00"), ("2025-06-10T09:00", "2025-06-11T01:00"),
    ])
func aNapDoesNotSplitTheNight(_ nap: String, _ evening: String) async throws {
    let bench = DayBench(try at(nap))
    try await bench.start(at: nap)
    try await bench.end(cues: 6)
    try await bench.start(at: evening)
    #expect(await bench.cueTime == 1_740)
    try await bench.end(cues: 6)
    #expect(bench.setting.withLock { $0.sleep?.start } == (try at(evening)))
    try await bench.start(at: "2025-06-11T04:30")
    #expect(try await bench.day == at("2025-06-10T18:00"))
    #expect(await bench.cueTime == 1_680)
}

/// Someone who goes to bed early still has one sleep.
@Test(.timeLimit(.minutes(1))) func anEarlyBedtimeIsOneSleep() async throws {
    let bench = DayBench(try at("2025-06-10T19:00"))
    try await bench.start(at: "2025-06-10T19:00")
    try await bench.end(cues: 6)
    try await bench.start(at: "2025-06-11T03:10")
    try await bench.end(cues: 6)
    #expect(bench.setting.withLock { $0.sleep?.start } == (try at("2025-06-10T19:00")))
    // An afternoon nap belongs to the new day.
    try await bench.start(at: "2025-06-11T14:00")
    #expect(try await bench.day == at("2025-06-11T18:00"))
}

/// A restart after a flight plans from the sessions of the day in which the sleep began.
@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        ("Europe/Berlin", "2025-06-11T07:00"), ("America/Vancouver", "2025-06-11T07:00"),
        ("Asia/Tokyo", "2025-06-11T04:30"),
    ])
func aFlightDoesNotChangeTheSessions(_ zone: String, _ restart: String) async throws {
    let bench = DayBench(try at("2025-06-10T23:45"))
    let today = try [
        session("2025-06-10T04:00"), session("2025-06-10T09:00"),
        session("2025-06-10T22:30", minutes: 30),
    ]
    let others = try [session("2025-06-10T03:30", minutes: 20), session("2025-06-09T22:30")]
    bench.setting.withLock { $0.sessions = today + others }
    try await bench.start(at: "2025-06-10T23:45")
    #expect(try bench.planned().sessions == today)
    try await bench.end(cues: 6)
    bench.setting.withLock { $0.zone = zone }
    try await bench.start(at: restart)
    #expect(try bench.planned().sessions == today)
    #expect(try await bench.day == at("2025-06-10T18:00"))
}

/// A nap, a flight, study late in the evening: a restart of that night plans from the same sessions.
@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        ("Europe/Berlin", "2025-06-10T18:00", "America/Toronto"),
        ("America/Toronto", "2025-06-10T18:00", "America/Vancouver"),
        ("America/Toronto", "2025-06-10T18:00", "Europe/London"),
    ])
func aRestartAfterANapAndAFlight(_ from: String, _ night: String, _ to: String) async throws {
    let bench = DayBench(try at("2025-06-10T09:00", from))
    bench.setting.withLock { $0.zone = from }
    bench.clock.set(try at("2025-06-10T09:00", from))
    try await bench.startAfterACheck()
    try await bench.end(cues: 6)
    func local(_ time: String) throws -> StudySession {
        var session = try session(time)
        let start = try at(time, to)
        session.start = start
        session.end = start + 1_200
        return session
    }
    let today = try [local("2025-06-10T19:00"), local("2025-06-10T22:15")]
    // In the hours of the other zone, this one could count. It is studied before the restart.
    let tomorrow = try local("2025-06-11T04:00")
    bench.setting.withLock {
        $0.zone = to
        $0.sessions = today + [tomorrow]
    }
    bench.clock.set(try at("2025-06-10T23:00", to))
    try await bench.startAfterACheck()
    #expect(try bench.planned().sessions == today)
    #expect(await bench.cueTime == 1_740)
    try await bench.end(cues: 6)
    for time in ["2025-06-11T02:00", "2025-06-11T04:30"] {
        bench.clock.set(try at(time, to))
        try await bench.startAfterACheck()
        #expect(try bench.planned().sessions == today, "\(time)")
        #expect(try await bench.day == at(night, from), "\(time)")
        try await bench.end(cues: 6)
    }
    #expect(try await bench.nights.nights(last: 9).count == 1)
}

/// After a flight east, 18:00 of the nap's zone comes after bedtime. The evening begins at 18:00 here.
@Test(
    .timeLimit(.minutes(1)),
    arguments: ["2025-06-10T06:00", "2025-06-10T11:00"], ["2025-06-10T22:00", "2025-06-10T22:30"])
func aFlightEastDoesNotMakeBedtimeANap(_ nap: String, _ bedtime: String) async throws {
    let bench = DayBench(try at(nap))
    try await bench.start(at: nap)
    try await bench.end(cues: 6)
    bench.setting.withLock { $0.zone = "Europe/London" }
    for (time, left) in [
        (bedtime, 1_740.0), ("2025-06-11T04:30", 1_680), ("2025-06-11T05:30", 1_620),
    ] {
        bench.clock.set(try at(time, "Europe/London"))
        try await bench.startAfterACheck()
        #expect(await bench.cueTime == left, "\(time)")
        #expect(try await bench.day == at("2025-06-10T18:00"), "\(time)")
        try await bench.end(cues: 6)
    }
}

/// A night on a plane that flies west, then the evening again: bedtime there is a sleep of its own.
@Test(.timeLimit(.minutes(1))) func aFlightWestDoesNotSplitTheNight() async throws {
    let london = "Europe/London"
    let bench = DayBench(try at("2025-06-10T19:00", london))
    bench.setting.withLock { $0.zone = london }
    try await bench.startAfterACheck()
    try await bench.end(cues: 6)
    let evening = try session("2025-06-10T23:05")
    bench.setting.withLock {
        $0.zone = "America/Toronto"
        $0.sessions = [evening]
    }
    for (time, left) in [("2025-06-10T23:30", 1_740.0), ("2025-06-11T04:30", 1_680)] {
        try await bench.start(at: time)
        #expect(try bench.planned().sessions == [evening], "\(time)")
        #expect(await bench.cueTime == left, "\(time)")
        #expect(try await bench.day == at("2025-06-10T18:00", london), "\(time)")
        try await bench.end(cues: 6)
    }
}

/// In bed at 17:30: a first restart after 04:00 is still that sleep.
@Test(.timeLimit(.minutes(1))) func aBedtimeBeforeSixIsNotSplit() async throws {
    let bench = DayBench(try at("2025-06-10T17:30"))
    try await bench.start(at: "2025-06-10T17:30")
    try await bench.end(cues: 6)
    try await bench.start(at: "2025-06-11T04:30")
    #expect(try await bench.day == at("2025-06-10T18:00"))
    #expect(await bench.cueTime == 1_740)
}

/// A long night stays one night.
@Test(.timeLimit(.minutes(1))) func anEveningSleepLastsItsTwelveHours() async throws {
    let bench = DayBench(try at("2025-06-10T20:00"))
    try await bench.start(at: "2025-06-10T20:00")
    try await bench.end(cues: 6)
    for time in ["2025-06-11T03:59", "2025-06-11T04:00", "2025-06-11T07:59"] {
        try await bench.start(at: time)
        #expect(try await bench.day == at("2025-06-10T18:00"))
        try await bench.end(cues: 0)
    }
    try await bench.start(at: "2025-06-11T08:00")
    #expect(try await bench.day == at("2025-06-11T18:00"))
}

/// A clock that was wrong for a while must not hide the sleep that really goes on.
@Test(.timeLimit(.minutes(1))) func aRememberedStartInTheFutureIsIgnored() async throws {
    let first = DayBench(try at("2025-06-10T22:00"))
    try await first.start(at: "2025-06-10T22:00")
    var wrong = try #require(first.setting.withLock { $0.sleep })
    try await first.end(cues: 60)
    wrong.start = try at("2025-06-20T22:00")
    wrong.night = try at("2025-06-20T18:00")
    let second = DayBench(
        try at("2025-06-11T04:30"), nights: try await first.nights.nights(last: 1))
    second.setting.withLock { [wrong] in $0.sleep = wrong }
    try await second.start(at: "2025-06-11T04:30")
    #expect(try await second.day == at("2025-06-10T18:00"))
    #expect(await second.cueTime == 1_200)
}
