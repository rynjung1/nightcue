import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 10c. A night ends by itself after 12 hours, and a coordinator can be closed for good.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let cue = CueAction.play(sigA, level: ceiling)

/// Waits that the test ends. One that is cancelled ends by itself, as `Task.sleep` does, unless it is deaf.
final class Waits: Sendable {
    private struct State: Sendable {
        var asked: [Duration] = []
        var cancelled = 0
        var open: Set<Int> = []
    }
    private let state = Mutex(State())
    let isDeaf: Bool
    init(isDeaf: Bool = false) { self.isDeaf = isDeaf }

    var asked: [Duration] { state.withLock { $0.asked } }
    var cancelled: Int { state.withLock { $0.cancelled } }
    func end(_ number: Int) { state.withLock { _ = $0.open.insert(number) } }

    func wait(_ duration: Duration) async throws {
        let number = state.withLock {
            $0.asked.append(duration)
            return $0.asked.count - 1
        }
        while !state.withLock({ $0.open.contains(number) }) {
            if Task.isCancelled, !isDeaf {
                state.withLock { $0.cancelled += 1 }
                throw CancellationError()
            }
            // Deaf waits must not spin for the rest of a test that failed.
            if Task.isCancelled { try? await Task.sleep(for: .zero) }
            await Task.yield()
        }
    }

    func until(_ condition: (Waits) -> Bool) async throws {
        while !condition(self) {
            try Task.checkCancellation()
            await Task.yield()
        }
    }
}

extension DayBench {
    convenience init(
        _ waits: Waits, holdSave: Hold? = nil, holdAfterPlay: Hold? = nil,
        holdMicrophone: Hold? = nil, extraTime: (@Sendable () -> @Sendable () -> Void)? = nil
    ) throws {
        self.init(
            try at("2025-06-10T22:00"), holdAfterPlay: holdAfterPlay, holdSave: holdSave,
            holdMicrophone: holdMicrophone, wait: { try await waits.wait($0) },
            extraTime: extraTime)
    }

    fileprivate func waitUntilNoNightRuns() async throws {
        while await coordinator.isNightRunning {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    fileprivate func studySoundStarts() async throws {
        while (try? await coordinator.studySound.start(signature: sigA, mode: .alone)) == nil {
            try Task.checkCancellation()
            await Task.yield()
        }
        await coordinator.studySound.stop()
    }

    fileprivate var ends: Int { engine.calls.filter { $0 == .endNight }.count }
}

@Test(.timeLimit(.minutes(1))) func aNightEndsAfterTwelveHours() async throws {
    let waits = Waits()
    let bench = try DayBench(waits)
    bench.setting.withLock { $0.controller = scripted([[cue], [cue]]) }
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    #expect(waits.asked.isEmpty, "the 12 hours begin with the night")
    try await bench.start()
    try await waits.until { $0.asked == [.seconds(12 * 3_600)] }
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    #expect(await bench.coordinator.isNightRunning)
    waits.end(0)
    try await bench.waitUntilNoNightRuns()
    #expect(bench.engine.noiseLevel == nil && bench.engine.calls.last == .endNight)
    try await bench.waitUntilSaved { $0.cues.count == 1 && $0.stops == [.userEnded] }
    try await bench.studySoundStarts()
    // A new night needs a new check.
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await bench.start() }
}

/// Each start has its own 12 hours, and those of an earlier night never end a later one.
@Test(.timeLimit(.minutes(1)), arguments: [false, true])
func theTwelveHoursAreOfTheLatestStart(_ isDeaf: Bool) async throws {
    let waits = Waits(isDeaf: isDeaf)
    let bench = try DayBench(waits)
    try await bench.startAfterACheck()
    try await waits.until { $0.asked.count == 1 }
    await bench.coordinator.endNight()
    if !isDeaf { try await waits.until { $0.cancelled == 1 } }
    try await bench.startAfterACheck()
    try await waits.until { $0.asked.count == 2 }
    let ends = bench.ends
    waits.end(0)
    try await Task.sleep(for: .milliseconds(50))
    #expect(await bench.coordinator.isNightRunning)
    #expect(bench.ends == ends)
    waits.end(1)
    try await bench.waitUntilNoNightRuns()
}

/// Start Night is opened in the moment in which the 12 hours are over.
@Test(.timeLimit(.minutes(1))) func theLastEndLeavesANewStartNightOpen() async throws {
    let waits = Waits()
    let hold = Hold(isArmed: false)
    let bench = try DayBench(waits, holdMicrophone: hold)
    try await bench.startAfterACheck()
    try await waits.until { $0.asked.count == 1 }
    await hold.arm()
    let preparing = Task { try await bench.coordinator.prepare() }
    await hold.untilSomeoneWaits()
    waits.end(0)
    // The end has to queue behind it. No step shows it.
    try await Task.sleep(for: .milliseconds(50))
    await hold.open()
    try await preparing.value
    try await Task.sleep(for: .milliseconds(50))
    try await bench.hearIt()
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    try await bench.start()
}

@Test(.timeLimit(.minutes(1))) func aStartThatFailsCountsNoHours() async throws {
    let waits = Waits()
    let bench = try DayBench(waits)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    bench.engine.failNext(with: NightAudioError.invalidLevel)
    await #expect(throws: NightAudioError.invalidLevel) { try await bench.start() }
    #expect(waits.asked.count == waits.cancelled)
}

// MARK: Closed for good

/// "Delete everything" closes the coordinator first. Nothing of the night may be written after that.
@Test(.timeLimit(.minutes(1))) func closingEndsTheNightWithoutSavingIt() async throws {
    let waits = Waits()
    let bench = try DayBench(waits)
    bench.setting.withLock { $0.controller = scripted([[cue]]) }
    try await bench.startAfterACheck()
    try await bench.waitUntilSaved { $0.cues.isEmpty }
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    let count = bench.saved.count
    await bench.coordinator.close()
    #expect(bench.engine.calls.last == .endNight)
    #expect(await !bench.coordinator.isNightRunning)
    #expect(await bench.coordinator.record == nil)
    try await waits.until { $0.cancelled == 1 }
    await #expect(throws: NightCoordinatorError.closed) { try await bench.coordinator.prepare() }
    await #expect(throws: NightCoordinatorError.closed) { try await bench.start() }
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
        try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    }
    await bench.coordinator.leave()
    await bench.coordinator.endNight()
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    await bench.coordinator.close()
    #expect(bench.saved.count == count)
}

/// The study sound and a check that play when it is closed stop.
@Test(.timeLimit(.minutes(1))) func closingSilencesEverything() async throws {
    let studying = try DayBench(Waits())
    try await studying.coordinator.studySound.start(signature: sigA, mode: .alone)
    await studying.coordinator.close()
    #expect(studying.player.playing == nil)

    let checking = try DayBench(Waits())
    try await checking.coordinator.prepare()
    try await checking.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    await checking.coordinator.close()
    #expect(checking.check.calls.last == .cancel)
    await #expect(throws: (any Error).self) { try await checking.coordinator.hearingCheck.heard() }
}

@Test(.timeLimit(.minutes(1))) func anUnsavedNightIsDroppedWhenClosing() async throws {
    let bench = try DayBench(Waits())
    try await bench.startAfterACheck()
    try await bench.waitUntilSaved { _ in true }
    bench.setting.withLock { $0.saveFailures = 1 }
    await bench.coordinator.endNight()
    #expect(bench.setting.withLock { $0.saveFailures } == 0)
    let count = bench.saved.count
    await bench.coordinator.close()
    try? await bench.coordinator.prepare()
    await bench.coordinator.endNight()
    #expect(bench.saved.count == count)
}

/// A save that is on its way would land after the deletion, so closing waits for it.
@Test(.timeLimit(.minutes(1))) func closingWaitsForASaveOnItsWay() async throws {
    let hold = Hold()
    let bench = try DayBench(Waits(), holdSave: hold)
    bench.setting.withLock { $0.controller = scripted([[cue]]) }
    try await bench.startAfterACheck()
    await hold.untilSomeoneWaits()
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    let isClosed = Mutex(false)
    let closing = Task {
        await bench.coordinator.close()
        isClosed.withLock { $0 = true }
    }
    try await bench.waitUntilNoNightRuns()
    try await Task.sleep(for: .milliseconds(50))
    #expect(!isClosed.withLock { $0 })
    await hold.open()
    await closing.value
    #expect(bench.saved.map(\.cues.count) == [0], "only the save that was on its way")
}

@Test(.timeLimit(.minutes(1))) func aLateCueIsNotSavedAfterClosing() async throws {
    let hold = Hold()
    let bench = try DayBench(Waits(), holdAfterPlay: hold)
    bench.setting.withLock { $0.controller = scripted([[cue]]) }
    try await bench.startAfterACheck()
    try await bench.waitUntilSaved { _ in true }
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    await bench.coordinator.endNight()
    await bench.coordinator.close()
    let count = bench.saved.count
    await hold.open()
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.saved.count == count)
}
