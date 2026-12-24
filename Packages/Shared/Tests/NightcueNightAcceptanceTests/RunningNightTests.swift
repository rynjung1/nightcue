import Foundation
import NightcueCore
import NightcueNight
import NightcuePolicy
import NightcueTestSupport
import Synchronization
import Testing

// Task 10a. The running night: levels to Sensing, estimates and events to the controller, one at a time,
// and its actions to the engine.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let evening = "2025-06-10T22:00"

/// A controller that answers as the test says.
func scripted(_ script: [[CueAction]]) -> @Sendable (NightPlan) -> any CueControlling {
    { _ in FakeCueController(script: script) }
}

private let cue = CueAction.play(sigA, level: ceiling)

extension DayBench {
    static func running(
        _ controller: (@Sendable (NightPlan) -> any CueControlling)? = nil, holdPlay: Hold? = nil,
        holdAfterPlay: Hold? = nil, holdSave: Hold? = nil, cueTime: TimeInterval = 1_800
    ) async throws -> DayBench {
        let bench = DayBench(
            try at(evening), plannedCueTime: cueTime, holdPlay: holdPlay,
            holdAfterPlay: holdAfterPlay, holdSave: holdSave)
        bench.setting.withLock { $0.controller = controller }
        try await bench.startAfterACheck()
        return bench
    }

    /// The microphone gives a level, and Sensing answers it with this estimate.
    func give(_ estimate: SleepEstimate) {
        setting.withLock { $0.estimates[estimate.time] = estimate }
        engine.send(
            MicLevelSample(time: estimate.time, rms: DBFS(value: -60), cuePlaying: false))
    }

    func waitUntilHandled(_ count: Int) async throws {
        while setting.withLock({ $0.handled }) < count {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Lets `seconds` pass, gives an estimate for that moment, and waits until it was handled.
    func sleep(
        _ seconds: TimeInterval = 10, onset: Date? = nil, pDeep: Double = 0.9,
        stirring: Bool = false, signalOK: Bool = true
    ) async throws {
        clock.advance(by: seconds)
        let handled = setting.withLock { $0.handled }
        give(
            SleepEstimate(
                time: clock.now, sleepOnset: onset, pDeep: pDeep, stirring: stirring,
                signalOK: signalOK))
        try await waitUntilHandled(handled + 1)
        // The coordinator answers once it has looked at the clock and called the engine.
        _ = await coordinator.plan
    }

    func hear(_ event: AudioEvent) async throws {
        let handled = setting.withLock { $0.handled }
        engine.send(event)
        try await waitUntilHandled(handled + 1)
    }

    /// Waits until the record says so: an action goes on after the controller has answered.
    func waitFor(_ condition: (NightSummary) -> Bool) async throws {
        while true {
            if let record = await coordinator.record, condition(record) { return }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    fileprivate var stopCount: Int { engine.calls.filter { $0 == .stopCues }.count }
}

/// A whole night on the real planner and controller.
@Test(.timeLimit(.minutes(1))) func aWholeNight() async throws {
    let studied = try session("2025-06-10T20:00")
    let last = NightSummary(
        plan: samplePlan(night: try at("2025-06-09T18:00")), lightsOut: try at("2025-06-09T23:00"),
        sleepOnset: nil,
        cues: [
            CueEvent(
                time: try at("2025-06-10T00:30"), signatureID: sigA, level: ceiling, pDeep: 0.9)
        ], stops: [.userEnded], healthStages: [])
    let bench = DayBench(
        try at(evening), nights: [last],
        planner: NightPlanner(controlSignature: SignatureID(rawValue: "control")))
    bench.setting.withLock {
        $0.sessions = [studied]
        $0.controller = { CueController(plan: $0) }
    }
    try await bench.startAfterACheck()
    let onset = try at("2025-06-10T22:20")
    while bench.clock.now < (try at("2025-06-11T06:00")) {
        let isAsleep = bench.clock.now >= onset
        let now = bench.clock.now + 10
        try await bench.sleep(
            onset: isAsleep ? onset : nil, pDeep: isAsleep ? 0.9 : 0,
            stirring: now == (try at("2025-06-10T22:45")))
    }
    try await bench.waitFor { $0.stops.contains(.windowEnded) || $0.stops.contains(.capReached) }
    let record = try #require(await bench.coordinator.record)
    #expect(record.sleepOnset == onset)
    #expect(record.lightsOut == (try at(evening)))
    #expect(record.plan.cued.map(\.subjectID) == [math.id])
    #expect(record.cues.count == 180)
    await bench.coordinator.endNight()
    let saved = try #require(await bench.nights.nights(last: 1).last)
    #expect(saved.cues.count == 180 && saved.sleepOnset == onset && saved.stops.last == .userEnded)
    #expect(bench.engine.played.count == record.cues.count)
    #expect(record.cues.allSatisfy { $0.level <= ceiling && $0.signatureID == sigA })
    #expect(record.cues.contains { $0.level == DBFS(value: -43) }, "stirring lowered the ceiling")
    #expect(
        record.cues.allSatisfy {
            (900...10_800).contains($0.time.timeIntervalSince(onset))
        })
    let gaps = zip(record.cues.dropFirst(), record.cues).map { $0.time.timeIntervalSince($1.time) }
    #expect(gaps.allSatisfy { $0 >= 10 })
    #expect(record.stops.first == .stirring)
}

@Test(.timeLimit(.minutes(1))) func onlyWhatWasPlayedIsRecorded() async throws {
    let bench = try await DayBench.running(scripted([[cue], [cue], [cue]]))
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    bench.engine.failNext(with: NightAudioError.cuesBlocked)
    try await bench.sleep()
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 2 }
    let record = try #require(await bench.coordinator.record)
    #expect(record.cues.map(\.time) == [try at(evening) + 10, try at(evening) + 30])
    #expect(await bench.coordinator.isNightRunning, "a refused cue doesn't end the night")
}

@Test(.timeLimit(.minutes(1))) func theLevelInTheRecordIsTheOnePlayed() async throws {
    let bench = try await DayBench.running(
        scripted([
            [.play(sigA, level: DBFS(value: -20))],
            [.stopCues(.stirring), .lowerCeiling(byDecibels: 3)], [cue],
            [.play(sigA, level: DBFS(value: -50))],
        ]))
    for _ in 0..<4 { try await bench.sleep() }
    try await bench.waitFor { $0.cues.count == 3 }
    #expect(await bench.coordinator.record?.cues.map(\.level.value) == [-40, -43, -50])
    #expect(bench.engine.played.map(\.level.value) == [-40, -43, -50])
}

/// If the ceiling can't be lowered, a later cue could be too loud, so there is none.
@Test(.timeLimit(.minutes(1))) func aCeilingThatCannotBeLoweredEndsTheCues() async throws {
    struct Broken: Error {}
    let bench = try await DayBench.running(scripted([[.lowerCeiling(byDecibels: 3)], [cue], []]))
    bench.engine.failNext(with: Broken())
    for _ in 0..<3 { try await bench.sleep() }
    #expect(bench.engine.played.isEmpty)
    #expect(bench.engine.calls.last == .stopCues)
    #expect(await bench.coordinator.isNightRunning)
}

/// An app that was held up must not play the cues of a time that has passed.
@Test(.timeLimit(.minutes(1)), arguments: [(5, true), (6, false), (3_600, false), (-60, false)])
func aLateCueIsDropped(_ late: Double, _ plays: Bool) async throws {
    let bench = try await DayBench.running(scripted([[cue], [cue]]))
    let time = try at(evening) + 100
    bench.clock.set(time + late)
    bench.give(
        SleepEstimate(time: time, sleepOnset: nil, pDeep: 0.9, stirring: false, signalOK: true))
    try await bench.waitUntilHandled(1)
    // The coordinator answers once it has looked at the clock.
    _ = await bench.coordinator.plan
    bench.clock.set(try at("2025-06-11T00:00"))
    try await bench.sleep()
    try await bench.waitFor { $0.cues.last?.time == bench.clock.now }
    #expect(await bench.coordinator.record?.cues.count == (plays ? 2 : 1))
    #expect(bench.engine.played.count == (plays ? 2 : 1))
}

/// Stops are never late: a stop from an old estimate still counts.
@Test(.timeLimit(.minutes(1))) func aLateStopStillStops() async throws {
    let bench = try await DayBench.running(
        scripted([[.stopCues(.stirring), .lowerCeiling(byDecibels: 3)]]))
    bench.clock.set(try at("2025-06-11T01:00"))
    bench.give(
        SleepEstimate(
            time: try at(evening) + 100, sleepOnset: nil, pDeep: 0, stirring: true, signalOK: true))
    try await bench.waitFor { $0.stops == [.stirring] }
    while bench.engine.ceiling != DBFS(value: -43) {
        try Task.checkCancellation()
        await Task.yield()
    }
    #expect(bench.stopCount == 1)
}

/// A call that begins and ends while the engine is busy: the estimates that waited come after it.
@Test(.timeLimit(.minutes(1))) func anEventComesBeforeEstimatesThatWait() async throws {
    let hold = Hold()
    let order = Order()
    let bench = try await DayBench.running({ _ in order.controller }, holdPlay: hold)
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    for second in 1...3 {
        bench.give(
            SleepEstimate(
                time: bench.clock.now + Double(second), sleepOnset: nil, pDeep: 0.9,
                stirring: false, signalOK: true))
    }
    bench.engine.send(.interruptionBegan)
    bench.engine.send(.interruptionEnded)
    // Both have to arrive before the engine goes on. No step shows it.
    try await Task.sleep(for: .milliseconds(100))
    #expect(order.seen == ["estimate"], "one at a time")
    await hold.open()
    try await bench.waitUntilHandled(6)
    #expect(
        order.seen == [
            "estimate", "interruptionBegan", "interruptionEnded", "estimate", "estimate",
            "estimate",
        ])
}

private final class LockedLog: Sendable {
    private let steps = Mutex<[String]>([])
    var all: [String] { steps.withLock { $0 } }
    func add(_ step: String) { steps.withLock { $0.append(step) } }
}

/// Writes down what the controller is asked, and plays one cue at the first question.
private final class Order: Sendable {
    private let log = LockedLog()
    var seen: [String] { log.all }
    var controller: any CueControlling { Controller(log: log) }

    private struct Controller: CueControlling {
        let log: LockedLog
        mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
            log.add("estimate")
            return log.all.count == 1 ? [cue] : []
        }
        mutating func handle(_ event: AudioEvent) -> [CueAction] {
            log.add("\(event)")
            return []
        }
    }
}

@Test(.timeLimit(.minutes(1))) func everyStopIsDoneButWrittenOnce() async throws {
    let stirring = CueAction.stopCues(.stirring)
    let lost = CueAction.stopCues(.signalLost)
    let bench = try await DayBench.running(
        scripted([[stirring, lost], [stirring, lost], [lost], [], [lost], [stirring, lost]]))
    for _ in 0..<6 { try await bench.sleep() }
    try await bench.waitFor { $0.stops.count == 4 }
    while bench.stopCount < 8 {
        try Task.checkCancellation()
        await Task.yield()
    }
    #expect(
        await bench.coordinator.record?.stops == [.stirring, .signalLost, .signalLost, .stirring])
    #expect(bench.stopCount == 8)
}

@Test(.timeLimit(.minutes(1))) func eventsReachTheControllerAndTheRecord() async throws {
    let bench = try await DayBench.running(
        scripted([
            [cue], [.stopCues(.interrupted)], [], [], [cue], [.stopCues(.routeChanged)], [],
        ]))
    let onset = try at(evening) - 1_000
    try await bench.sleep(onset: onset)
    try await bench.waitFor { $0.cues.count == 1 }
    try await bench.hear(.interruptionBegan)
    try await bench.sleep(onset: onset)
    try await bench.hear(.interruptionEnded)
    try await bench.sleep(onset: onset)
    try await bench.waitFor { $0.cues.count == 2 }
    try await bench.hear(.routeChanged)
    try await bench.sleep(onset: onset)
    try await bench.waitFor { $0.stops == [.interrupted, .routeChanged] }
    #expect(bench.engine.played.count == 2)
}

/// A night can begin during a call. The event for it came before the night, so only the engine knows.
@Test(.timeLimit(.minutes(1))) func aNightThatBeginsDuringACall() async throws {
    let bench = DayBench(try at(evening))
    bench.setting.withLock { $0.controller = scripted([[cue], [], [cue]]) }
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    bench.engine.send(.interruptionBegan)
    try await bench.start()
    try await bench.sleep()
    try await bench.hear(.interruptionEnded)
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    #expect(bench.engine.played.count == 1)
}

@Test(.timeLimit(.minutes(1))) func nothingPlaysAfterTheEnd() async throws {
    let hold = Hold()
    let bench = try await DayBench.running(
        scripted(Array(repeating: [cue], count: 9)), holdPlay: hold)
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    for second in 1...4 {
        bench.give(
            SleepEstimate(
                time: bench.clock.now + Double(second), sleepOnset: nil, pDeep: 0.9,
                stirring: false, signalOK: true))
    }
    await bench.coordinator.endNight()
    #expect(bench.engine.calls.last == .endNight, "End doesn't wait for the cue")
    await hold.open()
    try await Task.sleep(for: .milliseconds(50))
    #expect(bench.engine.played.isEmpty)
    #expect(bench.setting.withLock { $0.handled } == 1, "nothing is asked after the end")
    #expect(await bench.coordinator.record == nil)

    // The next night has its own controller and record.
    bench.setting.withLock { $0.controller = scripted([[], [cue]]) }
    try await bench.startAfterACheck()
    try await bench.sleep()
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
}

// MARK: Before a cue

/// Something newer already says that the user stirs, or that the microphone is gone.
@Test(.timeLimit(.minutes(1)), arguments: [(true, true), (false, false), (false, true)])
func aCueLooksAtTheEstimatesThatWait(_ stirring: Bool, _ signalOK: Bool) async throws {
    let hold = Hold()
    let bench = try await DayBench.running(scripted([[cue], [cue], []]), holdPlay: hold)
    try await bench.sleep()
    await hold.untilSomeoneWaits()
    bench.engine.failNext(with: NightAudioError.cuesBlocked)
    let start = bench.clock.now
    bench.clock.advance(by: 3)
    for (second, stirs, isOK) in [(1.0, false, true), (2, stirring, signalOK)] {
        bench.give(
            SleepEstimate(
                time: start + second, sleepOnset: nil, pDeep: 0.9, stirring: stirs, signalOK: isOK))
    }
    // Both have to arrive before the engine goes on. No step shows it.
    try await Task.sleep(for: .milliseconds(100))
    await hold.open()
    try await bench.waitUntilHandled(3)
    _ = await bench.coordinator.plan
    #expect(bench.engine.played.count == (stirring || !signalOK ? 0 : 1))
}

/// The controller counts from estimate to estimate, and one can be late. A second of haste is allowed.
@Test(.timeLimit(.minutes(1)), arguments: [(10.0, 2), (9, 2), (8, 1), (5, 1)])
func cuesKeepTheirDistanceInRealTime(_ distance: Double, _ count: Int) async throws {
    let bench = try await DayBench.running(scripted([[cue], [cue], [cue]]))
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    try await bench.sleep(distance)
    // From the last one that played, not from one that was dropped.
    try await bench.sleep(10)
    try await bench.waitFor { $0.cues.last?.time == bench.clock.now }
    #expect(await bench.coordinator.record?.cues.count == count + 1)
}

/// A clock that was set back doesn't silence the night.
@Test(.timeLimit(.minutes(1))) func aClockSetBackDoesNotStopTheCues() async throws {
    let bench = try await DayBench.running(scripted([[cue], [cue]]))
    try await bench.sleep()
    try await bench.sleep(-3_600)
    try await bench.waitFor { $0.cues.count == 2 }
}

@Test(.timeLimit(.minutes(1))) func anEstimateWithoutATimePlaysNothing() async throws {
    let bench = try await DayBench.running(scripted([[cue], [cue]]))
    let nan = Date(timeIntervalSinceReferenceDate: .nan)
    // The bench finds an estimate by the time of its level.
    bench.setting.withLock {
        $0.estimates[bench.clock.now] = SleepEstimate(
            time: nan, sleepOnset: nil, pDeep: 0.9, stirring: false, signalOK: true)
    }
    bench.engine.send(
        MicLevelSample(time: bench.clock.now, rms: DBFS(value: -60), cuePlaying: false))
    try await bench.waitUntilHandled(1)
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 1 }
    #expect(bench.engine.played.count == 1)
}

/// The controller also counts cues that were dropped. The record says "all used" only if they played.
@Test(.timeLimit(.minutes(1)), arguments: [(20.0, true), (30, false)])
func theRecordSaysCapReachedOnlyIfItWas(_ cueTime: Double, _ isWritten: Bool) async throws {
    let bench = try await DayBench.running(
        scripted([[cue], [cue], [.stopCues(.capReached)], [.stopCues(.stirring)]]),
        cueTime: cueTime)
    for _ in 0..<4 { try await bench.sleep() }
    try await bench.waitFor { $0.stops.last == .stirring }
    #expect(
        await bench.coordinator.record?.stops
            == (isWritten ? [.capReached, .stirring] : [.stirring]))
    #expect(bench.stopCount == 2)
}

// MARK: Several starts: what the first cue changes in the record

/// 05:00 with cues, then 22:00: the record says 05:00 until the evening plays a cue.
@Test(.timeLimit(.minutes(1))) func theFirstCueOfAnotherSleepReplacesItsTimes() async throws {
    let morning = try at("2025-06-10T05:00")
    var plan = samplePlan(night: try at("2025-06-10T18:00"))
    plan.uncuedControl = UUID()
    let old = NightSummary(
        plan: plan, lightsOut: morning, sleepOnset: morning + 600,
        cues: [CueEvent(time: morning + 1_800, signatureID: sigA, level: ceiling, pDeep: 0.8)],
        stops: [.stirring, .userEnded], healthStages: [])
    let bench = DayBench(try at(evening), nights: [old])
    bench.setting.withLock { $0.controller = scripted([[], [cue]]) }
    try await bench.startAfterACheck()
    let onset = try at(evening) + 5
    try await bench.sleep(onset: onset)
    var record = try #require(await bench.coordinator.record)
    #expect(record.lightsOut == morning && record.sleepOnset == morning + 600)
    #expect(record.plan.uncuedControl == plan.uncuedControl)
    try await bench.sleep(onset: onset)
    try await bench.waitFor { $0.cues.count == 2 }
    record = try #require(await bench.coordinator.record)
    #expect(record.lightsOut == (try at(evening)) && record.sleepOnset == onset)
    #expect(record.plan.uncuedControl == nil, "the new plan")
    #expect(record.plan.maxCueTime == 1_800, "the night's whole cue time, not what was left")
    #expect(record.stops == [.stirring])
}

/// The same sleep keeps its first times, also when a new plan plays its first cue.
@Test(.timeLimit(.minutes(1))) func theSameSleepKeepsItsFirstTimes() async throws {
    let first = try at(evening)
    let old = NightSummary(
        plan: samplePlan(night: try at("2025-06-10T18:00")), lightsOut: first,
        sleepOnset: first + 600, cues: [], stops: [.userEnded], healthStages: [])
    let bench = DayBench(try at("2025-06-11T01:00"), nights: [old])
    bench.setting.withLock { $0.controller = scripted([[cue]]) }
    try await bench.startAfterACheck()
    try await bench.sleep(onset: try at("2025-06-11T01:05"))
    try await bench.waitFor { $0.cues.count == 1 }
    let record = try #require(await bench.coordinator.record)
    #expect(record.lightsOut == first && record.sleepOnset == first + 600)
}

/// Tonight's control was already cued at noon, so this night has none.
@Test(.timeLimit(.minutes(1)), arguments: [true, false])
func aControlThatWasCuedIsNone(_ wasCued: Bool) async throws {
    let noon = try at("2025-06-10T12:30")
    let other = SignatureID(rawValue: "sig-02")
    var plan = samplePlan(night: try at("2025-06-10T18:00"))
    let old = NightSummary(
        plan: plan, lightsOut: noon, sleepOnset: nil,
        cues: [
            CueEvent(
                time: noon + 1_800, signatureID: wasCued ? sigA : other, level: ceiling, pDeep: 0.8)
        ], stops: [], healthStages: [])
    plan.uncuedControl = math.id
    let bench = DayBench(
        try at(evening), nights: [old], planner: FakeNightPlanner(plan: plan))
    bench.setting.withLock { $0.controller = scripted([[.play(other, level: ceiling)]]) }
    try await bench.startAfterACheck()
    try await bench.sleep()
    try await bench.waitFor { $0.cues.count == 2 }
    #expect(await bench.coordinator.record?.plan.uncuedControl == (wasCued ? nil : math.id))
}
