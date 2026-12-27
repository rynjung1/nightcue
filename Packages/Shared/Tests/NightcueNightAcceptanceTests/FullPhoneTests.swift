import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Testing

// Task 11. A night whose record can't be saved, for example because the phone is full.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let cue = CueAction.play(sigA, level: ceiling)
private let twelveHours = Duration.seconds(12 * 3_600)
private let minute = Duration.seconds(60)

extension DayBench {
    fileprivate var failuresLeft: Int { setting.withLock { $0.saveFailures } }

    fileprivate func waitUntil(_ condition: () async throws -> Bool) async throws {
        while try await !condition() {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// A night with one cue, whose record couldn't be saved at the end.
    fileprivate static func unsaved(_ waits: Waits, failures: Int) async throws -> DayBench {
        let bench = try DayBench(waits)
        bench.setting.withLock { $0.controller = scripted([[cue]]) }
        try await bench.startAfterACheck()
        try await waits.until { $0.asked == [twelveHours] }
        try await bench.waitUntilSaved { $0.cues.isEmpty }
        try await bench.sleep()
        try await bench.waitFor { $0.cues.count == 1 }
        bench.setting.withLock { $0.saveFailures = failures }
        await bench.coordinator.endNight()
        return bench
    }
}

@Test(.timeLimit(.minutes(1))) func anUnsavedEndIsTriedAgainEveryMinute() async throws {
    let waits = Waits()
    let bench = try await DayBench.unsaved(waits, failures: 3)
    let night = try at("2025-06-10T18:00")
    try await waits.until { $0.asked == [twelveHours, minute] }
    #expect(bench.failuresLeft == 2)
    #expect(await bench.coordinator.unsavedNights == [night])
    #expect(try await bench.nights.nights(last: 1).map(\.cues.count) == [0])
    #expect(try await bench.coordinator.nights(last: 1).map(\.cues.count) == [1])
    waits.end(1)
    try await waits.until { $0.asked == [twelveHours, minute, minute] }
    #expect(bench.failuresLeft == 1)
    waits.end(2)
    try await waits.until { $0.asked.count == 4 }
    waits.end(3)
    try await bench.waitUntilSaved { $0.cues.count == 1 && $0.stops == [.userEnded] }
    try await bench.waitUntil { await bench.coordinator.unsavedNights.isEmpty }
    try await Task.sleep(for: .milliseconds(50))
    #expect(waits.asked.count == 4, "once it is saved there is nothing to wait for")
}

/// The night after it begins before the minute is over.
@Test(.timeLimit(.minutes(1))) func aStartDoesNotWaitForTheRetry() async throws {
    let waits = Waits()
    let bench = try await DayBench.unsaved(waits, failures: 1)
    try await waits.until { $0.asked.count == 2 }
    bench.setting.withLock { $0.controller = scripted([]) }
    try await bench.startAfterACheck()
    #expect(await bench.cueTime == 1_790)
    try await bench.waitUntil { await bench.coordinator.unsavedNights.isEmpty }
    // The night's own wait was the first.
    try await waits.until { $0.cancelled == 2 }
    let count = bench.saved.count
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.saved.count == count, "saved with the start already")
    #expect(await bench.coordinator.isNightRunning)
}

/// A wait that goes on would hold the stores open, and everything couldn't be deleted for a minute.
@Test(.timeLimit(.minutes(1))) func closingEndsTheRetries() async throws {
    let waits = Waits()
    let bench = try await DayBench.unsaved(waits, failures: 1)
    try await waits.until { $0.asked.count == 2 }
    let count = bench.saved.count
    await bench.coordinator.close()
    #expect(await bench.coordinator.unsavedNights.isEmpty)
    try await waits.until { $0.cancelled == 2 }
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.saved.count == count && waits.asked.count == 2)
}

/// Nothing can be saved from the start to the morning, and then there is room again.
@Test(.timeLimit(.minutes(1))) func aPhoneThatIsFullAllNight() async throws {
    let waits = Waits()
    let bench = try DayBench(waits)
    bench.setting.withLock {
        $0.saveFailures = 1_000
        $0.controller = scripted(Array(repeating: [cue], count: 180))
    }
    try await bench.startAfterACheck()
    for _ in 0..<180 { try await bench.sleep() }
    try await bench.waitFor { $0.cues.count == 180 }
    #expect(await bench.coordinator.unsavedNights.count == 1)
    await bench.coordinator.endNight()
    // 30 minutes: one try at the start, one a minute, and the end. On a slow machine some of them become one.
    #expect((966...985).contains(bench.failuresLeft), "\(bench.failuresLeft) left")
    #expect(bench.saved.isEmpty)
    #expect(try await bench.coordinator.nights(last: 9).map(\.cues.count) == [180])
    bench.setting.withLock { $0.saveFailures = 0 }
    try await waits.until { $0.asked.count == 2 }
    waits.end(1)
    try await bench.waitUntilSaved { $0.cues.count == 180 && $0.stops == [.userEnded] }
}

/// The store gives one night, and the unsaved one is newer.
@Test(.timeLimit(.minutes(1))) func anUnsavedNightCountsAsOneOfTheLatest() async throws {
    let waits = Waits()
    let old = NightSummary(
        plan: samplePlan(night: try at("2025-06-08T18:00")), lightsOut: try at("2025-06-08T23:00"),
        sleepOnset: nil, cues: [], stops: [], healthStages: [])
    let bench = try DayBench(waits)
    try await bench.nights.save(old)
    bench.setting.withLock { $0.saveFailures = 1_000 }
    try await bench.startAfterACheck()
    await bench.coordinator.endNight()
    let night = try at("2025-06-10T18:00")
    #expect(try await bench.coordinator.nights(last: 1).map(\.plan.night) == [night])
    #expect(
        try await bench.coordinator.nights(last: 2).map(\.plan.night) == [old.plan.night, night])
    #expect(try await bench.coordinator.nights(last: 0).isEmpty)
}

/// Nobody may take what can't be read for "no nights".
@Test(.timeLimit(.minutes(1))) func readingTheNightsCanFail() async throws {
    let bench = try DayBench(Waits())
    bench.nights.failNext(with: Unreadable())
    await #expect(throws: Unreadable.self) { try await bench.coordinator.nights(last: 1) }
}
