import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// The running night, with a controller and a sleep signal that the test writes.

private let sigA = SignatureID(rawValue: "sig-01")
private let sigB = SignatureID(rawValue: "sig-02")
private let ceiling = DBFS(value: -40)
private let ten = Date(timeIntervalSince1970: 1_749_592_800)  // 2025-06-10, 22:00 UTC
private let hour = 3_600.0
private let cue = CueAction.play(sigA, level: ceiling)

private func plan(maxCueTime: TimeInterval = 1_800, control: SubjectID? = nil) -> NightPlan {
    NightPlan(
        night: ten - 4 * hour, cued: [], uncuedControl: control, isAdaptationNight: false,
        controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: maxCueTime,
        ceiling: ceiling)
}

private func estimate(_ time: Date, onset: Date? = nil, pDeep: Double = 0.9) -> SleepEstimate {
    SleepEstimate(time: time, sleepOnset: onset, pDeep: pDeep, stirring: false, signalOK: true)
}

/// Stops calls halfway until the test lets them go on.
private actor Gate {
    private(set) var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false
    func pass() async {
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }
    func open() {
        isOpen = true
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
    /// Hands over the first call that waits, and holds the others.
    func takeFirst() -> CheckedContinuation<Void, Never>? {
        waiting.isEmpty ? nil : waiting.removeFirst()
    }
}

/// What the test sets and sees. Estimates go in by hand, so no microphone level is needed.
private final class Script: SleepSignalSource {
    struct State {
        var answers: [[CueAction]] = []
        var asked = 0
        var plans: [NightPlan] = []
        var lightsOut: [Date] = []
        var estimates: AsyncStream<SleepEstimate>.Continuation?
    }
    let state = Mutex(State())

    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
    {
        let (stream, continuation) = AsyncStream.makeStream(of: SleepEstimate.self)
        state.withLock {
            $0.lightsOut.append(lightsOut)
            $0.estimates = continuation
        }
        return stream
    }

    func controller(_ plan: NightPlan) -> any CueControlling {
        state.withLock { $0.plans.append(plan) }
        return Controller(script: self)
    }

    private struct Controller: CueControlling {
        let script: Script
        func next() -> [CueAction] {
            script.state.withLock {
                $0.asked += 1
                return $0.answers.isEmpty ? [] : $0.answers.removeFirst()
            }
        }
        mutating func handle(_ estimate: SleepEstimate) -> [CueAction] { next() }
        mutating func handle(_ event: AudioEvent) -> [CueAction] { next() }
    }
}

/// What the test does while the engine begins, and what it sees when the engine ends.
private final class Hooks: Sendable {
    let onBegin = Mutex<@Sendable () async -> Void>({})
    let onMicrophone = Mutex<@Sendable () async -> Void>({})
    /// For each end, whether the task that asked for it was cancelled.
    let cancelledEnds = Mutex<[Bool]>([])
}

/// The fake engine, whose cues and lowered ceilings can be held after they were done.
private struct HeldEngine: NightAudioEngine {
    let base: FakeNightAudioEngine
    let gate: Gate?
    let hooks: Hooks
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
        await hooks.onBegin.withLock { $0 }()
    }
    func play(signature: SignatureID, level: DBFS) async throws {
        try await base.play(signature: signature, level: level)
        await gate?.pass()
    }
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        await gate?.pass()
        return try await base.lowerCeiling(byDecibels: decibels)
    }
    func stopCues() async { await base.stopCues() }
    func endNight() async {
        hooks.cancelledEnds.withLock { $0.append(Task.isCancelled) }
        await base.endNight()
    }
    func events() -> AsyncStream<AudioEvent> { base.events() }
    func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
}

/// The fake store, with something that the test does before a save, and after a reading.
private final class HeldStore: NightLogStore {
    let base: FakeNightLogStore
    let onSave = Mutex<@Sendable () async throws -> Void>({})
    let onRead = Mutex<@Sendable () async throws -> Void>({})
    init(_ base: FakeNightLogStore) { self.base = base }
    func save(_ summary: NightSummary) async throws {
        try await onSave.withLock { $0 }()
        try await base.save(summary)
    }
    func nights(last count: Int) async throws -> [NightSummary] {
        let nights = try await base.nights(last: count)
        try await onRead.withLock { $0 }()
        return nights
    }
    func deleteAll() async throws { try await base.deleteAll() }
}

private struct Running {
    let clock = FakeClock(now: ten)
    let engine = FakeNightAudioEngine()
    let script = Script()
    let nights: FakeNightLogStore
    let store: HeldStore
    let hooks = Hooks()
    let coordinator: NightCoordinator

    init(
        nights saved: [NightSummary] = [], plan: NightPlan = plan(), subjects: [Subject] = [],
        gate: Gate? = nil, sleep: SleepStart? = nil,
        save: (@Sendable (SleepStart) async throws -> Void)? = nil,
        wait: (@Sendable (Duration) async throws -> Void)? = nil,
        extraTime: (@Sendable () -> @Sendable () -> Void)? = nil
    ) {
        nights = FakeNightLogStore(nights: saved)
        store = HeldStore(nights)
        let begin = ContinuousClock.now
        coordinator = NightCoordinator(
            engine: HeldEngine(base: engine, gate: gate, hooks: hooks),
            hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: FakeStudySoundPlayer(),
            microphoneIsAllowed: { [hooks] in
                await hooks.onMicrophone.withLock { $0 }()
                return true
            },
            studyData: StudyData(
                settle: {}, usableSessions: { _, _ in [] },
                subjects: FakeSubjectStore(subjects: subjects), nights: store),
            planner: FakeNightPlanner(plan: plan), maxCueTime: { 1_800 }, clock: clock,
            sleepMemory: SleepMemory(load: { sleep }, save: { try await save?($0) }),
            sleepSignal: script, makeController: { [script] in script.controller($0) },
            calendar: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = .gmt
                return calendar
            }, now: { [clock] in begin + .seconds(clock.now.timeIntervalSince(ten)) }, wait: wait,
            extraTime: extraTime)
    }

    func start(_ answers: [[CueAction]]) async throws {
        script.state.withLock { $0.answers = answers }
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
    }

    func give(_ estimate: SleepEstimate) {
        _ = script.state.withLock { $0.estimates?.yield(estimate) }
    }

    func waitUntil(_ isTrue: () async -> Bool) async throws {
        while !(await isTrue()) {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Gives an estimate for ten seconds later, and waits until the controller was asked and the coordinator
    /// has looked at the clock.
    func sleep(onset: Date? = nil) async throws {
        clock.advance(by: 10)
        let asked = asked
        give(estimate(clock.now, onset: onset))
        try await waitUntil { self.asked > asked }
        _ = await coordinator.plan
    }

    var asked: Int { script.state.withLock { $0.asked } }
    var saved: [NightSummary] {
        nights.calls.compactMap { if case .save(let summary) = $0 { summary } else { nil } }
    }
    var cues: Int { get async { await coordinator.record?.cues.count ?? 0 } }
}

/// Lets other tasks go on where no step shows that they did.
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(20))
}

/// The controller gets what earlier cues left, and Sensing the time of the start.
@Test func theControllerAndSensingGetTheirPartOfTheStart() async throws {
    let earlier = NightSummary(
        plan: plan(), lightsOut: ten - 9 * hour, sleepOnset: nil,
        cues: [
            CueEvent(time: ten - 8 * hour, signatureID: sigA, level: ceiling, pDeep: 0.9)
        ], stops: [], healthStages: [])
    let night = Running(nights: [earlier])
    try await night.start([])
    let state = night.script.state.withLock { ($0.plans.map(\.maxCueTime), $0.lightsOut) }
    #expect(state.0 == [1_790])
    #expect(state.1 == [ten])
}

/// Only an estimate can say that the user is in deep sleep.
@Test(.timeLimit(.minutes(1))) func anEventNeverPlaysACue() async throws {
    let night = Running()
    try await night.start([[cue, .stopCues(.interrupted)], [cue]])
    night.engine.send(.interruptionEnded)
    try await night.waitUntil { night.engine.calls.contains(.stopCues) }
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    #expect(night.engine.played.count == 1)
}

/// The memory may be slow or hang. The night listens all the same.
@Test(.timeLimit(.minutes(1))) func theNightRunsWhileTheMemoryIsSaved() async throws {
    let gate = Gate()
    let night = Running(save: { _ in await gate.pass() })
    let start = Task { try await night.start([[.stopCues(.routeChanged)]]) }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    night.engine.send(.routeChanged)
    try await night.waitUntil { night.engine.calls.contains(.stopCues) }
    #expect(await night.coordinator.record?.stops == [.routeChanged])
    await gate.open()
    try await start.value
}

/// A cue of the first night comes back from the engine during the second.
@Test(.timeLimit(.minutes(1))) func aLateAnswerDoesNotReachTheNextNight() async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[cue, .stopCues(.stirring), cue]])
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    await night.coordinator.endNight()
    try await night.start([])
    await gate.open()
    await settle()
    #expect(await night.cues == 0)
    #expect(night.engine.played.count == 1)
    #expect(!night.engine.calls.contains(.stopCues), "the rest of the old answer is dropped")
}

/// The same for a ceiling that can't be lowered any more: that isn't the next night's fault.
@Test(.timeLimit(.minutes(1))) func aLateFailureDoesNotStopTheNextNight() async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[.lowerCeiling(byDecibels: 3)]])
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    await night.coordinator.endNight()
    await gate.open()
    await settle()
    #expect(!night.engine.calls.contains(.stopCues))
    try await night.start([[cue]])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
}

/// "Delete everything" lets go of the coordinator, which must not live on in a task.
@Test(.timeLimit(.minutes(1))) func afterTheEndNothingHoldsTheCoordinator() async throws {
    var night: Running? = Running()
    try await night?.start([[cue]])
    try await night?.sleep()
    await night?.coordinator.endNight()
    weak let coordinator = night?.coordinator
    #expect(coordinator != nil)
    night = nil
    while coordinator != nil {
        try Task.checkCancellation()
        await Task.yield()
    }
}

/// A nap with cues, an evening without any, and a restart: the first cue belongs to the evening.
@Test(.timeLimit(.minutes(1))) func theFirstCueAfterARestartGetsTheEveningsTime() async throws {
    let nap = NightSummary(
        plan: plan(), lightsOut: ten - 9 * hour, sleepOnset: ten - 8.5 * hour,
        cues: [CueEvent(time: ten - 8 * hour, signatureID: sigA, level: ceiling, pDeep: 0.9)],
        stops: [], healthStages: [])
    let night = Running(
        nights: [nap], sleep: SleepStart(night: ten - 4 * hour, start: ten - 2 * hour))
    try await night.start([[], [cue]])
    try await night.sleep(onset: ten + 5)
    #expect(await night.coordinator.record?.lightsOut == ten - 9 * hour)
    // Sensing may correct itself, but the first onset stays.
    try await night.sleep(onset: ten + 8)
    try await night.waitUntil { await night.cues == 2 }
    let record = try #require(await night.coordinator.record)
    #expect(record.lightsOut == ten - 2 * hour)
    #expect(record.sleepOnset == ten + 5)
}

/// A new record shows the onset at once. A time that is no number could not be saved, so it is left out.
@Test(.timeLimit(.minutes(1))) func theFirstRealOnsetIsWrittenDown() async throws {
    let night = Running()
    try await night.start([])
    try await night.sleep(onset: Date(timeIntervalSinceReferenceDate: .nan))
    #expect(await night.coordinator.record?.sleepOnset == nil)
    try await night.sleep(onset: ten + 7)
    try await night.sleep(onset: ten + 9)
    #expect(await night.coordinator.record?.sleepOnset == ten + 7)
    #expect(await night.coordinator.record?.lightsOut == ten)
}

/// The same sleep, whose first start saw no onset: it gets one with its first cue, not before.
@Test(.timeLimit(.minutes(1))) func aMissingOnsetComesWithTheFirstCue() async throws {
    let earlier = NightSummary(
        plan: plan(), lightsOut: ten - hour, sleepOnset: nil, cues: [], stops: [], healthStages: [])
    let night = Running(nights: [earlier])
    try await night.start([[], [cue]])
    try await night.sleep(onset: ten + 5)
    #expect(await night.coordinator.record?.sleepOnset == nil)
    try await night.sleep(onset: ten + 5)
    try await night.waitUntil { await night.cues == 1 }
    #expect(await night.coordinator.record?.sleepOnset == ten + 5)
    #expect(await night.coordinator.record?.lightsOut == ten - hour)
}

/// A level that the engine counts as -160 can be saved, and one it refuses isn't written down.
@Test(.timeLimit(.minutes(1))) func levelsAreWrittenAsTheEngineCountsThem() async throws {
    let night = Running()
    let levels = [-200, .nan, 3, -40].map { CueAction.play(sigB, level: DBFS(value: $0)) }
    try await night.start(levels.map { [$0] })
    for _ in levels { try await night.sleep() }
    try await night.waitUntil { await night.cues == 2 }
    #expect(await night.coordinator.record?.cues.map(\.level.value) == [-160, -40])
    #expect(await night.coordinator.record?.cues.allSatisfy { $0.signatureID == sigB } == true)
}

/// The time counts when the cue is played, not when the controller was asked.
@Test(.timeLimit(.minutes(1))) func aCueThatWaitedForAnActionIsDropped() async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[.lowerCeiling(byDecibels: 1), cue], [cue]])
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    night.clock.advance(by: 6)
    await gate.open()
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    #expect(night.engine.played == [.init(signature: sigA, level: DBFS(value: -41))])
}

/// Opening Start Night again ends the night. Its controller isn't asked any more.
@Test(.timeLimit(.minutes(1))) func openingStartNightStopsTheOldNight() async throws {
    let night = Running()
    try await night.start([[cue], [cue]])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    try await night.coordinator.prepare()
    night.give(estimate(night.clock.now))
    await settle()
    #expect(night.asked == 1)
    #expect(await night.coordinator.record == nil)
    #expect(await night.coordinator.plan == nil)
}

/// Two calls are two stops. A lost microphone goes on through a call and is written once.
@Test(.timeLimit(.minutes(1))) func everyEventIsWrittenDown() async throws {
    let night = Running()
    let lost = [CueAction.stopCues(.signalLost)]
    let call = [CueAction.stopCues(.interrupted)]
    try await night.start([lost, call, call, lost])
    try await night.sleep()
    for asked in 2...3 {
        night.engine.send(.interruptionBegan)
        try await night.waitUntil { night.asked == asked }
    }
    try await night.sleep()
    #expect(await night.coordinator.record?.stops == [.signalLost, .interrupted, .interrupted])
    try await night.waitUntil { night.engine.calls.count { $0 == .stopCues } == 4 }
}

/// A cue without an onset is not to be expected, but the onset may still come.
@Test(.timeLimit(.minutes(1))) func anOnsetAfterTheFirstCueCounts() async throws {
    let nap = NightSummary(
        plan: plan(), lightsOut: ten - 9 * hour, sleepOnset: ten - 8.5 * hour, cues: [], stops: [],
        healthStages: [])
    let night = Running(nights: [nap])
    try await night.start([[cue], []])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    #expect(await night.coordinator.record?.sleepOnset == nil)
    try await night.sleep(onset: ten + 5)
    #expect(await night.coordinator.record?.sleepOnset == ten + 5)
}

/// End has to wait for its turn here, but the controller isn't asked any more.
@Test(.timeLimit(.minutes(1))) func endStopsTheNightBeforeItsTurn() async throws {
    let gate = Gate()
    let night = Running(save: { _ in await gate.pass() })
    let start = Task { try await night.start([[cue], [cue]]) }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    let end = Task { await night.coordinator.endNight() }
    try await night.waitUntil { night.engine.calls.last == .endNight }
    night.give(estimate(night.clock.now))
    await settle()
    #expect(night.asked == 1)
    await gate.open()
    try await start.value
    await end.value
    #expect(await night.coordinator.record == nil)
}

/// The cap counts the cues that played, and says nothing once no cue may play.
@Test(.timeLimit(.minutes(1)), arguments: [true, false])
func theCapIsNotWrittenAfterACeilingThatCannotBeLowered(_ works: Bool) async throws {
    let night = Running(plan: plan(maxCueTime: 10))
    try await night.start([[cue], [.lowerCeiling(byDecibels: 3)], [.stopCues(.capReached)], []])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    if !works { night.engine.failNext(with: NightAudioError.invalidCeilingReduction) }
    for _ in 0..<3 { try await night.sleep() }
    #expect(await night.coordinator.record?.stops == (works ? [.capReached] : []))
}

/// The distance counts from when a cue began, not from when the engine answered.
@Test(.timeLimit(.minutes(1))) func theDistanceCountsFromTheBeginningOfACue() async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[cue], [cue]])
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    night.clock.advance(by: 6)
    await gate.open()
    try await night.waitUntil { await night.cues == 1 }
    night.clock.advance(by: -6)
    try await night.sleep()
    try await night.waitUntil { await night.cues == 2 }
}

// MARK: Saving

private struct Full: Error {}

/// The engine hangs in a cue. What was written down before is saved all the same.
@Test(.timeLimit(.minutes(1))) func anEngineThatHangsDoesNotHoldUpTheSaves() async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[.stopCues(.stirring), cue]])
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    night.clock.advance(by: 60)
    night.give(estimate(night.clock.now))
    try await night.waitUntil { night.saved.last?.stops == [.stirring] }
    await gate.open()
}

/// An event saves what is due as well: the estimates may have ended.
@Test(.timeLimit(.minutes(1))) func anEventSavesWhatIsDue() async throws {
    let night = Running()
    try await night.start([[cue]])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    night.clock.advance(by: 49)
    night.engine.send(.interruptionEnded)
    try await night.waitUntil { night.asked == 2 }
    await settle()
    #expect(night.saved.count == 1, "59 seconds")
    night.clock.advance(by: 1)
    night.engine.send(.interruptionEnded)
    try await night.waitUntil { night.saved.last?.cues.count == 1 }
}

@Test(.timeLimit(.minutes(1))) func aCancelledCallerDoesNotCancelTheSave() async throws {
    let night = Running()
    try await night.start([[cue]])
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    night.store.onSave.withLock { $0 = { try Task.checkCancellation() } }
    let end = Task {
        while !Task.isCancelled { await Task.yield() }
        await night.coordinator.endNight()
    }
    end.cancel()
    await end.value
    #expect(night.saved.last?.stops == [.userEnded])
}

/// The save of the last night ends while the start reads, which still finds the older record.
@Test(.timeLimit(.minutes(1))) func aSaveThatEndsDuringAReadingIsKnown() async throws {
    let saving = Gate()
    let reading = Gate()
    let night = Running()
    try await night.start([[cue]])
    try await night.waitUntil { night.saved.count == 1 }
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    night.store.onSave.withLock { $0 = { await saving.pass() } }
    let end = Task { await night.coordinator.endNight() }
    try await night.waitUntil { await !saving.waiting.isEmpty }
    try await night.waitUntil { await !night.coordinator.isNightRunning }
    try await night.coordinator.prepare()
    try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    _ = try await night.coordinator.hearingCheck.heard()
    night.store.onRead.withLock { $0 = { await reading.pass() } }
    let start = Task { try await night.coordinator.startNight(noiseLevel: DBFS(value: -50)) }
    try await night.waitUntil { await !reading.waiting.isEmpty }
    await saving.open()
    await end.value
    await reading.open()
    try await start.value
    #expect(await night.coordinator.plan?.maxCueTime == 1_790)
}

/// A phone that was full for two nights: both records are saved when there is room again, oldest first.
@Test(.timeLimit(.minutes(1))) func severalUnsavedNightsAreKept() async throws {
    let night = Running()
    night.store.onSave.withLock { $0 = { throw Full() } }
    for day in 0..<2 {
        night.clock.set(ten + Double(day) * 24 * hour)
        try await night.start([[cue]])
        try await night.sleep()
        try await night.waitUntil { await night.cues == 1 }
        await night.coordinator.endNight()
    }
    #expect(night.saved.isEmpty)
    night.store.onSave.withLock { $0 = {} }
    try await night.coordinator.prepare()
    try await night.waitUntil { night.saved.count == 2 }
    #expect(night.saved.map(\.plan.night) == [ten - 4 * hour, ten + 20 * hour])
    await night.coordinator.leave()
    try await night.coordinator.prepare()
    await settle()
    #expect(night.saved.count == 2, "what is saved isn't saved again")
}

/// The end is told from the last estimate that came, also if the controller hasn't seen it.
@Test(.timeLimit(.minutes(1)), arguments: ["none", "waits", "no time", "future"])
func theLastEstimateTellsHowTheNightEnded(_ last: String) async throws {
    let gate = Gate()
    let night = Running(gate: gate)
    try await night.start([[cue]])
    if last == "waits" {
        try await night.sleep()
        try await night.waitUntil { await gate.waiting.count == 1 }
        var lost = estimate(night.clock.now)
        lost.signalOK = false
        night.give(lost)
        await settle()
    } else if last == "no time" {
        night.give(estimate(Date(timeIntervalSinceReferenceDate: .nan)))
        try await night.waitUntil { night.asked == 1 }
    } else if last == "future" {
        // The clock was set back. The estimate is not old.
        try await night.sleep()
        try await night.waitUntil { await gate.waiting.count == 1 }
        night.clock.advance(by: -hour)
    }
    await night.coordinator.endNight()
    await night.coordinator.endNight()
    #expect(night.saved.last?.stops == (last == "future" ? [.userEnded] : []))
    await gate.open()
}

/// An onset is a change too, but not while an earlier record still shows its own.
@Test(.timeLimit(.minutes(1)), arguments: [true, false])
func anOnsetIsSavedOnceTheRecordShowsIt(_ isNew: Bool) async throws {
    let nap = NightSummary(
        plan: plan(), lightsOut: ten - 9 * hour, sleepOnset: nil, cues: [], stops: [],
        healthStages: [])
    let night = Running(nights: isNew ? [] : [nap])
    try await night.start([])
    try await night.waitUntil { night.saved.count == 1 }
    for _ in 0..<20 { try await night.sleep(onset: ten + 5) }
    await settle()
    #expect(night.saved.count == (isNew ? 2 : 1))
    #expect(night.saved.last?.sleepOnset == (isNew ? ten + 5 : nil))
}

/// The end comes while the start is still being saved: one after the other, and the end isn't forgotten.
@Test(.timeLimit(.minutes(1))) func theEndIsSavedAfterASaveThatStillRuns() async throws {
    let gate = Gate()
    let going = Mutex((now: 0, most: 0))
    let night = Running()
    night.store.onSave.withLock {
        $0 = {
            going.withLock {
                $0.now += 1
                $0.most = max($0.most, $0.now)
            }
            await gate.pass()
            going.withLock { $0.now -= 1 }
        }
    }
    try await night.start([[cue]])
    try await night.waitUntil { await gate.waiting.count == 1 }
    try await night.sleep()
    try await night.waitUntil { await night.cues == 1 }
    let end = Task { await night.coordinator.endNight() }
    try await night.waitUntil { await !night.coordinator.isNightRunning }
    await settle()
    await gate.open()
    await end.value
    #expect(going.withLock { $0.most } == 1)
    #expect(night.saved.map(\.cues.count) == [0, 1])
    #expect(night.saved.last?.stops == [.userEnded])
}

/// The engine answers for the last cue while the next start reads, and the store is slow.
@Test(.timeLimit(.minutes(1))) func aCueThatComesDuringAReadingIsKnown() async throws {
    let playing = Gate()
    let reading = Gate()
    let saving = Gate()
    let night = Running(gate: playing)
    try await night.start([[cue]])
    try await night.sleep()
    try await night.waitUntil { await playing.waiting.count == 1 }
    await night.coordinator.endNight()
    try await night.coordinator.prepare()
    try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    _ = try await night.coordinator.hearingCheck.heard()
    night.store.onRead.withLock { $0 = { await reading.pass() } }
    night.store.onSave.withLock { $0 = { await saving.pass() } }
    let start = Task { try await night.coordinator.startNight(noiseLevel: DBFS(value: -50)) }
    try await night.waitUntil { await !reading.waiting.isEmpty }
    await playing.open()
    try await night.waitUntil { await !saving.waiting.isEmpty }
    await reading.open()
    try await start.value
    #expect(await night.coordinator.plan?.maxCueTime == 1_790)
    await saving.open()
}

// MARK: The last end, and closing

/// The night that ends itself must not be cut short: the engine and the record need a task that goes on.
@Test(.timeLimit(.minutes(1))) func theNightIsNotEndedByACancelledTask() async throws {
    let gate = Gate()
    let night = Running(wait: { _ in await gate.pass() })
    try await night.start([])
    try await night.waitUntil { await gate.waiting.count == 1 }
    await gate.open()
    try await night.waitUntil { await !night.coordinator.isNightRunning }
    #expect(night.hooks.cancelledEnds.withLock { $0 } == [false])
}

/// A wait that fails by itself says nothing about the time.
@Test(.timeLimit(.minutes(1))) func aWaitThatFailsDoesNotEndTheNight() async throws {
    let failures = Mutex(0)
    let night = Running(wait: { _ in
        failures.withLock { $0 += 1 }
        throw Full()
    })
    try await night.start([])
    try await night.waitUntil { failures.withLock { $0 } == 1 }
    await settle()
    #expect(await night.coordinator.isNightRunning)
}

/// Whatever is on its way when the coordinator is closed ends as closed, and in silence.
@Test(.timeLimit(.minutes(1)), arguments: ["prepare", "failing prepare", "start", "beginning"])
func closingWhileSomethingIsOnItsWay(_ what: String) async throws {
    let gate = Gate()
    let night = Running()
    if what == "start" || what == "beginning" {
        try await night.coordinator.prepare()
        try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await night.coordinator.hearingCheck.heard()
    }
    let fails = what == "failing prepare"
    if what == "beginning" {
        night.hooks.onBegin.withLock { $0 = { await gate.pass() } }
    } else {
        night.store.onRead.withLock {
            $0 = {
                await gate.pass()
                if fails { throw Full() }
            }
        }
    }
    let call = Task {
        if what.hasSuffix("prepare") {
            try await night.coordinator.prepare()
        } else {
            try await night.coordinator.startNight(noiseLevel: DBFS(value: -50))
        }
    }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    let closing = Task { await night.coordinator.close() }
    await settle()
    #expect(what != "beginning" || night.engine.calls.last == .endNight, "at once")
    await gate.open()
    await #expect(throws: NightCoordinatorError.closed) { try await call.value }
    await closing.value
    #expect(night.engine.ceiling == nil)
    #expect(await !night.coordinator.isNightRunning)
    #expect(night.saved.isEmpty)
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
        try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    }
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
}

/// The memory of the last sleep is deleted too, so closing waits until it is written.
@Test(.timeLimit(.minutes(1))) func closingWaitsForTheMemory() async throws {
    let gate = Gate()
    let isWritten = Mutex(false)
    let night = Running(save: { _ in
        await gate.pass()
        isWritten.withLock { $0 = true }
    })
    let start = Task { try await night.start([]) }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    let closing = Task {
        await night.coordinator.close()
        return isWritten.withLock { $0 }
    }
    try await night.waitUntil { night.engine.calls.last == .endNight }
    night.give(estimate(night.clock.now))
    await settle()
    #expect(night.asked == 0, "the night stops at once")
    await gate.open()
    #expect(await closing.value)
    try await start.value
}

/// Two nights couldn't be saved, and the first of them is being tried when the coordinator is closed.
@Test(.timeLimit(.minutes(1))) func closingDropsWhatWaitsBehindASave() async throws {
    let gate = Gate()
    let night = Running()
    night.store.onSave.withLock { $0 = { throw Full() } }
    for day in 0..<2 {
        night.clock.set(ten + Double(day) * 24 * hour)
        try await night.start([])
        await night.coordinator.endNight()
    }
    night.store.onSave.withLock { $0 = { await gate.pass() } }
    try await night.coordinator.prepare()
    try await night.waitUntil { await gate.waiting.count == 1 }
    let closing = Task { await night.coordinator.close() }
    await settle()
    await gate.open()
    await closing.value
    #expect(night.saved.count == 1)
}

// MARK: After the night

/// Waits that the test ends by their number. A cancelled one throws.
private final class Timers: Sendable {
    struct State {
        var asked: [Duration] = []
        var over: Set<Int> = []
        var cancelled: [Int] = []
    }
    let state = Mutex(State())

    func wait(_ duration: Duration) async throws {
        let number = state.withLock {
            $0.asked.append(duration)
            return $0.asked.count - 1
        }
        while !state.withLock({ $0.over.contains(number) }) {
            do {
                try await Task.sleep(for: .milliseconds(1))
            } catch {
                state.withLock { $0.cancelled.append(number) }
                throw error
            }
        }
    }
    func end(_ number: Int) { state.withLock { _ = $0.over.insert(number) } }
    var asked: Int { state.withLock { $0.asked.count } }
    var cancelled: [Int] { state.withLock { $0.cancelled } }
}

/// The end was saved, and then a cue comes back from the engine that can't be.
@Test(.timeLimit(.minutes(1))) func aCueAfterTheEndIsTriedAgainToo() async throws {
    let gate = Gate()
    let timers = Timers()
    let night = Running(gate: gate, wait: { try await timers.wait($0) })
    try await night.start([[cue]])
    try await night.waitUntil { timers.asked == 1 }
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    await night.coordinator.endNight()
    #expect(await night.coordinator.unsavedNights.isEmpty)
    night.store.onSave.withLock { $0 = { throw Full() } }
    await gate.open()
    try await night.waitUntil { timers.asked == 2 }
    #expect(await night.coordinator.unsavedNights == [ten - 4 * hour])
    night.store.onSave.withLock { $0 = {} }
    timers.end(1)
    try await night.waitUntil { night.saved.last?.cues.count == 1 }
}

/// Opening Start Night ends the night. Its record is tried again while Start Night is open, and the wait
/// ends when another try saves it.
@Test(.timeLimit(.minutes(1))) func aNightEndedByStartNightIsTriedAgain() async throws {
    let timers = Timers()
    let night = Running(wait: { try await timers.wait($0) })
    try await night.start([])
    try await night.waitUntil { timers.asked == 1 }
    night.store.onSave.withLock { $0 = { throw Full() } }
    try await night.coordinator.prepare()
    try await night.waitUntil { timers.asked == 2 }
    timers.end(1)
    try await night.waitUntil { timers.asked == 3 }
    night.store.onSave.withLock { $0 = {} }
    try await night.coordinator.prepare()
    try await night.waitUntil { timers.cancelled.contains(2) }
    #expect(await night.coordinator.unsavedNights.isEmpty)
    await settle()
    #expect(timers.asked == 3)
}

/// The next minute begins only once the store has answered.
@Test(.timeLimit(.minutes(1))) func theMinuteBeginsAfterTheTry() async throws {
    let gate = Gate()
    let timers = Timers()
    let night = Running(wait: { try await timers.wait($0) })
    try await night.start([])
    try await night.waitUntil { night.saved.count == 1 && timers.asked == 1 }
    night.store.onSave.withLock {
        $0 = {
            await gate.pass()
            throw Full()
        }
    }
    let end = Task { await night.coordinator.endNight() }
    try await night.waitUntil { await gate.waiting.count == 1 }
    await settle()
    #expect(timers.asked == 1)
    await gate.open()
    await end.value
    try await night.waitUntil { timers.asked == 2 }
}

/// A wait that fails at once must not lead to one try after the other.
@Test(.timeLimit(.minutes(1))) func aWaitThatFailsEndsTheRetries() async throws {
    let tries = Mutex(0)
    let night = Running(wait: { _ in throw Full() })
    try await night.start([])
    try await night.waitUntil { night.saved.count == 1 }
    night.store.onSave.withLock {
        $0 = {
            tries.withLock { $0 += 1 }
            throw Full()
        }
    }
    await night.coordinator.endNight()
    await settle()
    #expect(tries.withLock { $0 } == 1)
}

/// A start whose memory hangs has the turn all night. The noise ends after 12 hours all the same.
@Test(.timeLimit(.minutes(1))) func theLastEndDoesNotWaitForTheMemory() async throws {
    let gate = Gate()
    let timers = Timers()
    let night = Running(
        save: { _ in await gate.pass() }, wait: { try await timers.wait($0) })
    let start = Task { try await night.start([]) }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    try await night.waitUntil { timers.asked == 1 }
    timers.end(0)
    try await night.waitUntil { night.engine.calls.last == .endNight }
    await gate.open()
    try await start.value
    try await night.waitUntil { await !night.coordinator.isNightRunning }
}

/// Start Night was opened in the moment in which the 12 hours are over: the engine hears of one end only.
@Test(.timeLimit(.minutes(1))) func theLastEndTellsTheEngineNothingOfAnOldNight() async throws {
    let gate = Gate()
    let timers = Timers()
    let night = Running(wait: { try await timers.wait($0) })
    try await night.start([])
    try await night.waitUntil { timers.asked == 1 }
    let ends = night.hooks.cancelledEnds.withLock { $0.count }
    // Held in the turn, before it ends the night.
    night.hooks.onMicrophone.withLock { $0 = { await gate.pass() } }
    let preparing = Task { try await night.coordinator.prepare() }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    timers.end(0)
    await settle()
    night.give(estimate(night.clock.now))
    await settle()
    #expect(night.asked == 0, "the night stops before its end has its turn")
    await gate.open()
    try await preparing.value
    await settle()
    #expect(night.hooks.cancelledEnds.withLock { $0.count } == ends + 1)
    try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
}

/// During a night the night itself asks for each try, also if the one before was still being tried again.
@Test(.timeLimit(.minutes(1))) func theNextNightTakesOverTheTries() async throws {
    let timers = Timers()
    let night = Running(wait: { try await timers.wait($0) })
    night.store.onSave.withLock { $0 = { throw Full() } }
    try await night.start([])
    try await night.waitUntil { timers.asked == 1 }
    await settle()
    #expect(timers.asked == 1, "nothing is waited for during the night")
    await night.coordinator.endNight()
    try await night.waitUntil { timers.asked == 2 }
    try await night.start([])
    try await night.waitUntil { timers.asked == 3 && timers.cancelled.sorted() == [0, 1] }
    await settle()
    #expect(timers.asked == 3, "only the 12 hours of the new night")
}

/// The end couldn't be saved, and then a cue comes back from the engine: one wait is enough for both.
@Test(.timeLimit(.minutes(1))) func aLateCueAddsNoSecondWait() async throws {
    let gate = Gate()
    let timers = Timers()
    let night = Running(gate: gate, wait: { try await timers.wait($0) })
    night.store.onSave.withLock { $0 = { throw Full() } }
    try await night.start([[cue]])
    try await night.waitUntil { timers.asked == 1 }
    try await night.sleep()
    try await night.waitUntil { await gate.waiting.count == 1 }
    await night.coordinator.endNight()
    try await night.waitUntil { timers.asked == 2 }
    await gate.open()
    try await night.waitUntil {
        (try? await night.coordinator.nights(last: 1).first?.cues.count) == 1
    }
    await settle()
    #expect(timers.asked == 2)
}

/// The 12 hours of an old night are over just as they are cancelled. The new night goes on asking.
@Test(.timeLimit(.minutes(1))) func anOldLastEndLeavesTheNewNightAlone() async throws {
    let gate = Gate()
    let night = Running(wait: { _ in await gate.pass() })
    try await night.start([])
    try await night.waitUntil { await gate.waiting.count == 1 }
    await night.coordinator.endNight()
    // Only the first wait is let go.
    let first = await gate.takeFirst()
    try await night.start([])
    try await night.waitUntil { await gate.waiting.count == 1 }
    first?.resume()
    await settle()
    try await night.sleep()
    #expect(await night.coordinator.isNightRunning)
    await gate.open()
    try await night.waitUntil { await !night.coordinator.isNightRunning }
}

// MARK: Extra time

/// Counts how often time was asked for and given back.
private final class Extra: Sendable {
    let asked = Mutex(0)
    let givenBack = Mutex(0)
    func ask() -> @Sendable () -> Void {
        asked.withLock { $0 += 1 }
        return { self.givenBack.withLock { $0 += 1 } }
    }
    var counts: [Int] { [asked.withLock { $0 }, givenBack.withLock { $0 }] }
}

/// Someone taps twice, and the store is slow.
@Test(.timeLimit(.minutes(1))) func twoEndsAtOnceAskOnce() async throws {
    let gate = Gate()
    let extra = Extra()
    let night = Running(extraTime: { extra.ask() })
    try await night.start([])
    try await night.waitUntil { night.saved.count == 1 }
    night.store.onSave.withLock { $0 = { await gate.pass() } }
    let ends = (0..<2).map { _ in Task { await night.coordinator.endNight() } }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    await settle()
    #expect(extra.counts == [1, 0])
    await gate.open()
    for end in ends { await end.value }
    #expect(extra.counts == [1, 1])
}

/// Neither saves an end that the user asked for: one goes on in Start Night, the other saves nothing.
@Test(.timeLimit(.minutes(1)), arguments: [true, false])
func startNightAndClosingAskForNoTime(_ closes: Bool) async throws {
    let extra = Extra()
    let night = Running(extraTime: { extra.ask() })
    try await night.start([])
    if closes {
        await night.coordinator.close()
    } else {
        try await night.coordinator.prepare()
    }
    #expect(await !night.coordinator.isNightRunning)
    await night.coordinator.endNight()
    #expect(extra.counts == [0, 0])
}

/// The last end queues behind a `prepare`, which ends the night first. Its time is given back all the same.
@Test(.timeLimit(.minutes(1))) func aLastEndThatComesTooLateGivesTheTimeBack() async throws {
    let gate = Gate()
    let timers = Timers()
    let extra = Extra()
    let night = Running(wait: { try await timers.wait($0) }, extraTime: { extra.ask() })
    try await night.start([])
    try await night.waitUntil { timers.asked == 1 }
    night.hooks.onMicrophone.withLock { $0 = { await gate.pass() } }
    let preparing = Task { try await night.coordinator.prepare() }
    try await night.waitUntil { await !gate.waiting.isEmpty }
    timers.end(0)
    try await night.waitUntil { extra.counts == [1, 0] }
    await gate.open()
    try await preparing.value
    try await night.waitUntil { extra.counts == [1, 1] }
}

/// Another start needn't wait until the store has answered the last end.
@Test(.timeLimit(.minutes(1))) func aSlowStoreAfterTheLastEndHoldsNobodyUp() async throws {
    let gate = Gate()
    let timers = Timers()
    let extra = Extra()
    let night = Running(wait: { try await timers.wait($0) }, extraTime: { extra.ask() })
    try await night.start([])
    try await night.waitUntil { night.saved.count == 1 && timers.asked == 1 }
    night.store.onSave.withLock { $0 = { await gate.pass() } }
    timers.end(0)
    try await night.waitUntil { await !night.coordinator.isNightRunning }
    try await night.coordinator.prepare()
    #expect(extra.counts == [1, 0])
    await gate.open()
    try await night.waitUntil { extra.counts == [1, 1] }
}

/// Only a missing file is an empty memory, and a failed write is told too.
@Test func aSleepFileThatCannotBeUsedThrows() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    // A folder where the file should be.
    let file = folder.appending(path: "sleep.json")
    try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
    await #expect(throws: (any Error).self) { try await SleepMemory(file: file).load() }
    await #expect(throws: (any Error).self) {
        try await SleepMemory(file: file).save(SleepStart(night: ten, start: ten))
    }
}

/// If the app is killed while it saves, the old sleep must still be whole. So a save never writes into the old
/// file, which a second name for it shows.
@Test func aSaveLeavesTheOldSleepFileWhole() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "sleep.json")
    let old = folder.appending(path: "old.json")
    try await SleepMemory(file: file).save(SleepStart(night: ten, start: ten))
    try FileManager.default.linkItem(at: file, to: old)
    try await SleepMemory(file: file).save(SleepStart(night: ten, start: ten + 60))
    #expect(try await SleepMemory(file: old).load()?.start == ten)
    #expect(try await SleepMemory(file: file).load()?.start == ten + 60)
}

#if os(macOS)
/// A folder that can't be marked, but could be written to.
@Test func withoutTheMarkNoSleepIsWritten() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let deny = try Process.run(
        URL(filePath: "/bin/chmod"),
        arguments: ["+a", "everyone deny writeextattr", folder.path])
    deny.waitUntilExit()
    try Data().write(to: folder.appending(path: "other"))
    await #expect(throws: (any Error).self) {
        try await SleepMemory(file: folder.appending(path: "sleep.json"))
            .save(SleepStart(night: ten, start: ten))
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["other"])
}
#endif
