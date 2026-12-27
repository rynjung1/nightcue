import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 10b. The record is saved while the night runs, and nothing ever waits for the store.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let cue = CueAction.play(sigA, level: ceiling)

extension DayBench {
    var saved: [NightSummary] {
        nights.calls.compactMap { if case .save(let summary) = $0 { summary } else { nil } }
    }

    /// Waits until the last save that worked is as asked.
    func waitUntilSaved(_ condition: (NightSummary) -> Bool) async throws {
        while true {
            if let last = saved.last, condition(last) { return }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    fileprivate func waitUntilAllSavesFailed() async throws {
        while setting.withLock({ $0.saveFailures }) > 0 {
            try Task.checkCancellation()
            await Task.yield()
        }
    }
}

private func cues(_ count: Int) -> @Sendable (NightPlan) -> any CueControlling {
    scripted(Array(repeating: [cue], count: count))
}

@Test(.timeLimit(.minutes(1))) func theRecordIsSavedAtTheStart() async throws {
    let bench = try await DayBench.running()
    try await bench.waitUntilSaved { $0.lightsOut == bench.clock.now }
    #expect(bench.saved.last?.plan.night == (try at("2025-06-10T18:00")))
    #expect(bench.saved.last?.cues.isEmpty == true && bench.saved.last?.stops.isEmpty == true)
}

@Test(.timeLimit(.minutes(1))) func changesAreSavedAtMostOnceAMinute() async throws {
    let bench = try await DayBench.running(cues(60))
    for minute in 1...10 {
        for _ in 0..<6 { try await bench.sleep() }
        // What is older than a minute is safe, if the app is closed now.
        try await bench.waitUntilSaved { $0.cues.count >= 6 * (minute - 1) }
    }
    #expect((9...12).contains(bench.saved.count), "one at the start, then one a minute")
    let last = bench.saved.count
    for _ in 0..<60 { try await bench.sleep() }
    #expect(bench.saved.count <= last + 1, "without a change there is nothing to save")
    #expect(bench.saved.last?.cues.count == 60)
}

/// During a call iOS may stop the app, and then no estimate comes that could save the reason.
@Test(.timeLimit(.minutes(1)), arguments: [AudioEvent.interruptionBegan, .routeChanged])
func whyAnEventStoppedTheCuesIsSavedAtOnce(_ event: AudioEvent) async throws {
    let reason = event == .routeChanged ? StopReason.routeChanged : .interrupted
    let bench = try await DayBench.running(scripted([[cue], [.stopCues(reason)], []]))
    try await bench.waitUntilSaved { $0.cues.isEmpty }
    try await bench.sleep()
    // A call that begins while the cue is on its way to the engine silences it.
    try await bench.waitFor { $0.cues.count == 1 }
    try await bench.hear(event)
    try await bench.waitUntilSaved { $0.stops == [reason] && $0.cues.count == 1 }
    let count = bench.saved.count
    try await bench.hear(.interruptionEnded)
    _ = await bench.coordinator.plan
    // Nothing shows that no save is on its way.
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.saved.count == count, "an event that changes nothing saves nothing")
}

/// `.userEnded` means that the night was fine until someone ended it.
@Test(
    .timeLimit(.minutes(1)),
    arguments: [
        (0, true, true), (60, true, true), (61, true, false), (0, false, false),
        (28_800, true, false),
    ] as [(Double, Bool, Bool)])
func theEndIsSaved(_ silence: Double, _ signalOK: Bool, _ isUserEnded: Bool) async throws {
    let bench = try await DayBench.running(scripted([[cue], [.stopCues(.stirring)]]))
    try await bench.sleep()
    try await bench.sleep(signalOK: signalOK)
    bench.clock.advance(by: silence)
    await bench.coordinator.endNight()
    let last = try #require(await bench.nights.nights(last: 1).last)
    #expect(last.cues.count == 1)
    #expect(last.stops == (isUserEnded ? [.stirring, .userEnded] : [.stirring]))
}

/// Neither the night, nor its end, nor the study sound, nor the next start waits for the store.
@Test(.timeLimit(.minutes(1))) func aStoreThatHangsHoldsUpNothing() async throws {
    let hold = Hold()
    let bench = try await DayBench.running(cues(9), holdSave: hold)
    await hold.untilSomeoneWaits()
    for _ in 0..<9 { try await bench.sleep() }
    try await bench.waitFor { $0.cues.count == 9 }
    let hasReturned = Mutex(false)
    let end = Task {
        await bench.coordinator.endNight()
        hasReturned.withLock { $0 = true }
    }
    while await bench.coordinator.isNightRunning {
        try Task.checkCancellation()
        await Task.yield()
    }
    while (try? await bench.coordinator.studySound.start(signature: sigA, mode: .alone)) == nil {
        try Task.checkCancellation()
        await Task.yield()
    }
    await bench.coordinator.studySound.stop()
    bench.setting.withLock { $0.controller = scripted([[cue]]) }
    try await bench.startAfterACheck()
    #expect(await bench.cueTime == 1_710, "the start knows the cues that aren't saved")
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 10 }
    #expect(!hasReturned.withLock { $0 }, "iOS may stop the app after End: its caller has to know")
    await hold.open()
    await end.value
    await bench.coordinator.endNight()
    #expect(try await bench.nights.nights(last: 9).map(\.cues.count) == [10])
    #expect(bench.saved.map(\.cues.count) == bench.saved.map(\.cues.count).sorted(), "in order")
}

@Test(.timeLimit(.minutes(1))) func aSaveThatFailsIsTriedAgain() async throws {
    let bench = DayBench(try at("2025-06-10T22:00"))
    bench.setting.withLock {
        $0.saveFailures = 1
        $0.controller = scripted([[], [], []])
    }
    try await bench.startAfterACheck()
    try await bench.waitUntilAllSavesFailed()
    try await bench.sleep()
    #expect(bench.saved.isEmpty, "not at once: a full phone stays full for a while")
    try await bench.sleep(60)
    try await bench.waitUntilSaved { $0.cues.isEmpty }
}

/// Start Night, opened during a night, ends that night first.
@Test(.timeLimit(.minutes(1))) func startNightSavesTheNightThatRuns() async throws {
    let bench = try await DayBench.running(cues(1))
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    try await bench.coordinator.prepare()
    try await bench.waitUntilSaved { $0.cues.count == 1 && $0.stops == [.userEnded] }
    await bench.coordinator.leave()
}

/// The end couldn't be saved. The next start knows it all the same, and saves it.
@Test(.timeLimit(.minutes(1)), arguments: ["the same night", "the next night"])
func anUnsavedNightIsKept(_ next: String) async throws {
    let bench = try await DayBench.running(cues(3))
    try await bench.waitUntilSaved { $0.cues.isEmpty }
    for _ in 0..<3 { try await bench.sleep() }
    try await bench.waitFor { $0.cues.count == 3 }
    bench.setting.withLock { $0.saveFailures = 1 }
    await bench.coordinator.endNight()
    #expect(bench.saved.last?.cues.count == 0)
    if next == "the next night" { bench.clock.set(try at("2025-06-11T22:00")) }
    try await bench.coordinator.prepare()
    try await bench.waitUntilSaved { $0.cues.count == 3 && $0.stops == [.userEnded] }
    try await bench.hearIt()
    bench.setting.withLock { $0.controller = scripted([]) }
    try await bench.start()
    #expect(await bench.cueTime == (next == "the same night" ? 1_770 : 1_800))
    #expect(try bench.planned().history.last?.cues.count == 3)
}

/// End doesn't wait for the engine. If the cue did sound, it still counts.
@Test(.timeLimit(.minutes(1))) func aCueThatSoundsAtTheEndIsCounted() async throws {
    let hold = Hold()
    let bench = try await DayBench.running(cues(1), holdAfterPlay: hold)
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    await bench.coordinator.endNight()
    #expect(bench.engine.played.count == 1 && bench.saved.last?.cues.count == 0)
    await hold.open()
    try await bench.waitUntilSaved { $0.cues.count == 1 }
    #expect(bench.saved.last?.stops == [.userEnded])
    try await bench.startAfterACheck()
    #expect(await bench.cueTime == 1_790)
}

/// If the next night has begun by then, it is too late: that night has the record now.
@Test(.timeLimit(.minutes(1))) func aLateCueDoesNotOverwriteTheNextNight() async throws {
    let hold = Hold()
    let bench = try await DayBench.running(cues(1), holdAfterPlay: hold)
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    await bench.coordinator.endNight()
    bench.setting.withLock { $0.controller = scripted([[.stopCues(.stirring)]]) }
    try await bench.startAfterACheck()
    try await bench.sleep()
    try await bench.waitFor { $0.stops == [.stirring] }
    // The first start, its end, and the second start.
    try await bench.waitUntilSaved { _ in bench.saved.count == 3 }
    await hold.open()
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.saved.count == 3)
    #expect(await bench.coordinator.record?.stops == [.stirring])
    await bench.coordinator.endNight()
    let last = try #require(await bench.nights.nights(last: 1).last)
    #expect(last.stops == [.stirring, .userEnded])
}
