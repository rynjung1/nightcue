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
    #expect(second.planner.calls.isEmpty, "nothing new was studied, so the plan stays")
}

@Test(.timeLimit(.minutes(1))) func theSameSleepKeepsItsPlanUnlessSomethingWasStudied() async throws
{
    let bench = DayBench(try at("2025-06-10T12:30"))
    let morning = try session("2025-06-10T09:00")
    bench.setting.withLock { $0.sessions = [morning] }
    try await bench.start(at: "2025-06-10T12:30")
    #expect(bench.planner.calls.count == 1)
    try await bench.end(cues: 12)

    try await bench.start(at: "2025-06-10T13:00")
    #expect(bench.planner.calls.count == 1, "cues were played, and nothing is new")
    let first = try #require(await bench.coordinator.record)
    #expect(first.lightsOut == (try at("2025-06-10T12:30")))
    try await bench.end(cues: 0)

    let afternoon = try session("2025-06-10T15:00")
    bench.setting.withLock { $0.sessions = [morning, afternoon] }
    try await bench.start(at: "2025-06-10T23:00")
    #expect(bench.planner.calls.count == 2)
    #expect(try bench.planned().sessions == [morning, afternoon])
    #expect(await bench.cueTime == 1_680)
}

@Test(.timeLimit(.minutes(1))) func withoutACueTheSameSleepIsPlannedAgain() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    try await bench.start(at: "2025-06-10T22:00")
    try await bench.end(cues: 0)
    try await bench.start(at: "2025-06-10T22:10")
    #expect(bench.planner.calls.count == 2)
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
