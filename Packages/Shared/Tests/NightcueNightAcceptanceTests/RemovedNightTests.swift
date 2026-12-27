import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 20a. A night's record that can't be read is deleted when the user says so. How many cues it had is lost with it, so
// its sleep gets no more cues: otherwise a deletion would give one night the whole cue time twice.

/// The cue time that each night got.
private final class CueTimes: Sendable {
    private let all = Mutex<[TimeInterval]>([])
    var last: TimeInterval? { all.withLock { $0.last } }
    func watch(_ bench: DayBench) {
        bench.setting.withLock {
            $0.controller = { plan in
                self.all.withLock { $0.append(plan.maxCueTime) }
                return FakeCueController(plan: plan)
            }
        }
    }
}

/// Counts how often the record was really deleted.
private final class Deletions: Sendable {
    private let made = Mutex(0)
    var count: Int { made.withLock { $0 } }
    func delete(from bench: DayBench) async throws {
        made.withLock { $0 += 1 }
        try await bench.nights.deleteAll()
    }
}

private let bedtime = "2025-06-10T23:00"
/// The `plan.night` of that bedtime.
private let evening = "2025-06-10T18:00"

/// A night of this evening that has ended.
private func oneNight(_ times: CueTimes) async throws -> DayBench {
    let bench = DayBench(try at(bedtime))
    times.watch(bench)
    try await bench.startAfterACheck()
    #expect(times.last == 1_800)
    await bench.coordinator.endNight()
    return bench
}

/// The night is known, or nobody can say which one it was: then it could be this one.
@Test(.timeLimit(.minutes(1)), arguments: [evening, nil])
func aSleepWhoseRecordWasDeletedGetsNoMoreCues(_ night: String?) async throws {
    let times = CueTimes()
    let deletions = Deletions()
    let bench = try await oneNight(times)
    bench.clock.advance(by: 3_600)
    try await bench.coordinator.removeNight(night.map { try at($0) }) {
        try await deletions.delete(from: bench)
    }
    #expect(deletions.count == 1)
    // It starts all the same, with the noise. Also the second time.
    for _ in 1...2 {
        try await bench.startAfterACheck()
        #expect(times.last == 0)
        #expect(await bench.coordinator.isNightRunning)
        await bench.coordinator.endNight()
        bench.clock.advance(by: 1_800)
    }
    // The next evening is another sleep.
    bench.clock.advance(by: 20 * 3_600)
    try await bench.startAfterACheck()
    #expect(times.last == 1_800)
    await bench.coordinator.endNight()
}

/// Another coordinator with the same memory, as after a new start of the app.
@Test(.timeLimit(.minutes(1))) func thatIsRememberedByTheNextStartOfTheApp() async throws {
    let times = CueTimes()
    let bench = try await oneNight(times)
    try await bench.coordinator.removeNight(try at(evening)) { try await bench.nights.deleteAll() }

    let next = DayBench(try at("2025-06-11T01:00"))
    times.watch(next)
    next.setting.withLock { new in new.sleep = bench.setting.withLock { $0.sleep } }
    try await next.startAfterACheck()
    #expect(times.last == 0)
    await next.coordinator.endNight()
}

/// A nap and the night after it share a study day and a record, though they are two sleeps.
@Test(.timeLimit(.minutes(1))) func aDeletedNapLeavesNoCuesForTheNight() async throws {
    let times = CueTimes()
    let bench = DayBench(try at("2025-06-10T12:30"))
    times.watch(bench)
    try await bench.startAfterACheck()
    await bench.coordinator.endNight()
    let night = try #require(try await bench.nights.nights(last: 1).last?.plan.night)
    try await bench.coordinator.removeNight(night) { try await bench.nights.deleteAll() }

    bench.clock.advance(by: 10.5 * 3_600)
    try await bench.startAfterACheck()
    #expect(times.last == 0)
    await bench.coordinator.endNight()
}

/// An older night takes nothing from tonight.
@Test(.timeLimit(.minutes(1))) func anOlderNightCanGoWithoutLosingTonight() async throws {
    let times = CueTimes()
    let bench = DayBench(try at(bedtime))
    times.watch(bench)
    try await bench.coordinator.removeNight(try at("2025-06-07T18:00")) {}
    try await bench.startAfterACheck()
    #expect(times.last == 1_800)
    await bench.coordinator.endNight()
}

/// First what makes it safe, then the deletion. If that can't be written, the record stays.
@Test(.timeLimit(.minutes(1))) func withoutTheNoteNothingIsDeleted() async throws {
    let times = CueTimes()
    let deletions = Deletions()
    let bench = try await oneNight(times)
    bench.setting.withLock { $0.memoryFails = true }
    await #expect(throws: (any Error).self) {
        try await bench.coordinator.removeNight(try at(evening)) {
            try await deletions.delete(from: bench)
        }
    }
    #expect(deletions.count == 0)
}

/// If the deletion itself fails, the caller learns why.
@Test(.timeLimit(.minutes(1))) func aDeletionThatFailsSaysSo() async throws {
    let bench = try await oneNight(CueTimes())
    await #expect(throws: Unreadable.self) {
        try await bench.coordinator.removeNight(try at(evening)) { throw Unreadable() }
    }
}

@Test(.timeLimit(.minutes(1))) func nothingIsDeletedDuringANightOrAfterTheEnd() async throws {
    let deletions = Deletions()
    let bench = DayBench(try at(bedtime))
    try await bench.startAfterACheck()
    await #expect(throws: NightAudioError.alreadyRunning) {
        try await bench.coordinator.removeNight(try at("2025-06-07T18:00")) {
            try await deletions.delete(from: bench)
        }
    }
    #expect(await bench.coordinator.isNightRunning)
    await bench.coordinator.endNight()
    await bench.coordinator.close()
    await #expect(throws: NightCoordinatorError.closed) {
        try await bench.coordinator.removeNight(nil) { try await deletions.delete(from: bench) }
    }
    #expect(deletions.count == 0)
}

/// A nap in Los Angeles whose record is deleted, then a flight. The next evening in London is another study day.
@Test(.timeLimit(.minutes(1))) func aDeletedNapTakesNothingFromTheNextEvening() async throws {
    let times = CueTimes()
    let bench = DayBench(try at("2025-06-10T14:00", "America/Los_Angeles"))
    bench.setting.withLock { $0.zone = "America/Los_Angeles" }
    times.watch(bench)
    try await bench.startAfterACheck()
    await bench.coordinator.endNight()
    let night = try #require(try await bench.nights.nights(last: 1).last?.plan.night)
    try await bench.coordinator.removeNight(night) { try await bench.nights.deleteAll() }

    bench.setting.withLock { $0.zone = "Europe/London" }
    bench.clock.set(try at("2025-06-11T22:00", "Europe/London"))
    try await bench.startAfterACheck()
    #expect(times.last == 1_800)
    await bench.coordinator.endNight()
}

/// The sleep file was lost, so only the deletion is remembered. It is midnight in Toronto, where the night began, but
/// already the next study day in London.
@Test(.timeLimit(.minutes(1))) func aFlightDoesNotBringTheCuesBack() async throws {
    let times = CueTimes()
    let bench = DayBench(try at(bedtime))
    times.watch(bench)
    try await bench.coordinator.removeNight(try at(evening)) {}

    bench.setting.withLock { $0.zone = "Europe/London" }
    bench.clock.set(try at("2025-06-11T05:00", "Europe/London"))
    try await bench.startAfterACheck()
    #expect(times.last == 0)
    await bench.coordinator.endNight()
}

/// Damaged bytes can give a date that looks real but is wrong. What tells that this night's record is gone is that its
/// sleep is remembered, and no record of it is there. Task 20b.
@Test(.timeLimit(.minutes(1))) func aRecordDeletedUnderAWrongDateLeavesNoCues() async throws {
    let times = CueTimes()
    let bench = try await oneNight(times)
    try await bench.coordinator.removeNight(try at("2001-01-01T00:00")) {
        try await bench.nights.deleteAll()
    }
    // A new start of the app, which knows only the file.
    let next = DayBench(try at("2025-06-11T01:00"))
    times.watch(next)
    next.setting.withLock { new in new.sleep = bench.setting.withLock { $0.sleep } }
    try await next.startAfterACheck()
    #expect(times.last == 0)
    await next.coordinator.endNight()
}

/// The start after such a deletion knows that the record is gone, but can't write that down, and iOS closes the app. The
/// next start of the app finds the old file and a record again: the one that was planned without cues. Task 20c.
@Test(.timeLimit(.minutes(1))) func aNoteThatIsLostDoesNotBringTheCuesBack() async throws {
    let times = CueTimes()
    let bench = try await oneNight(times)
    try await bench.coordinator.removeNight(try at("2001-01-01T00:00")) {
        try await bench.nights.deleteAll()
    }
    let file = bench.setting.withLock { $0.sleep }

    let second = DayBench(try at("2025-06-11T00:30"))
    times.watch(second)
    second.setting.withLock { $0.sleep = file }
    try await second.coordinator.prepare()
    try await second.hearIt()
    second.setting.withLock { $0.memoryFails = true }
    try await second.start()
    #expect(times.last == 0)
    await second.coordinator.endNight()
    #expect(second.setting.withLock { $0.sleep } == file, "nothing was written down")
    let records = try await second.nights.nights(last: 9)
    #expect(records.count == 1)

    let third = DayBench(try at("2025-06-11T01:30"), nights: records)
    times.watch(third)
    third.setting.withLock { $0.sleep = file }
    for _ in 1...2 {
        try await third.startAfterACheck()
        #expect(times.last == 0)
        await third.coordinator.endNight()
        third.clock.advance(by: 1_800)
    }
    // The next evening is another sleep.
    third.clock.advance(by: 20 * 3_600)
    try await third.startAfterACheck()
    #expect(times.last == 1_800)
    await third.coordinator.endNight()
}

/// What that costs: who had set the cue time to 0 and raises it gets cues from the next study day on, also after a
/// new start of the app. Task 20c.
@Test(.timeLimit(.minutes(1))) func aCueTimeRaisedFromZeroCountsFromTheNextStudyDay() async throws {
    let times = CueTimes()
    let bench = DayBench(try at(bedtime))
    times.watch(bench)
    bench.setting.withLock { $0.maxCueTime = 0 }
    try await bench.startAfterACheck()
    await bench.coordinator.endNight()
    bench.setting.withLock { $0.maxCueTime = 1_800 }
    bench.clock.advance(by: 1_800)
    try await bench.startAfterACheck()
    #expect(times.last == 0)
    #expect(await bench.coordinator.isNightRunning)
    await bench.coordinator.endNight()

    let next = DayBench(
        try at("2025-06-11T22:00"), nights: try await bench.nights.nights(last: 9))
    times.watch(next)
    next.setting.withLock { new in new.sleep = bench.setting.withLock { $0.sleep } }
    try await next.startAfterACheck()
    #expect(times.last == 1_800)
    await next.coordinator.endNight()
}
