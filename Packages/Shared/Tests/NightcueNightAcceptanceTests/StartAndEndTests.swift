import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 9a. The coordinator alone starts a night, and no other sound plays around one.

private let quiet = DBFS(value: -50)
private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let silentPlan = NightPlan(
    night: .distantPast, cued: [], uncuedControl: nil, isAdaptationNight: false,
    controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800,
    ceiling: ceiling)

/// Everything the coordinator gets, and one list of what it did to all of them, in order.
private final class Bench: Sendable {
    let engine = FakeNightAudioEngine()
    let check: FakeHearingCheck
    let player = FakeStudySoundPlayer()
    let steps = Steps()
    let microphone: Microphone
    let coordinator: NightCoordinator

    init(
        microphone allowed: Bool = true, playerStart: Hold? = nil, playerStop: Hold? = nil,
        nightStart: Hold? = nil,
        checkBegin: Hold? = nil, checkHeard: Hold? = nil, checkCancel: Hold? = nil,
        time: TestTime = TestTime()
    ) {
        check = FakeHearingCheck(levelWhenHeard: ceiling, engine: engine)
        microphone = Microphone(allowed)
        coordinator = NightCoordinator(
            engine: LoggedEngine(base: engine, steps: steps, hold: nightStart),
            hearingCheck: LoggedCheck(
                base: check, steps: steps, hold: checkBegin, heardHold: checkHeard,
                cancelHold: checkCancel),
            studySound: LoggedPlayer(
                base: player, steps: steps, hold: playerStart, stopHold: playerStop),
            microphoneIsAllowed: { [microphone] in await microphone.isAllowed },
            studyData: StudyData(
                settle: { [steps] in await steps.add("settle") }, usableSessions: { _, _ in [] },
                subjects: FakeSubjectStore(), nights: FakeNightLogStore()),
            planner: FakeNightPlanner(plan: silentPlan), maxCueTime: { 1_800 },
            clock: FakeClock(now: Date(timeIntervalSince1970: 1_750_000_000)),
            sleepMemory: SleepMemory(load: { nil }, save: { _ in }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) },
            now: { time.now })
    }

    func start() async throws {
        try await coordinator.startNight(noiseLevel: quiet)
    }

    func hearIt() async throws {
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        #expect(try await coordinator.hearingCheck.heard() == ceiling)
    }

    /// The way Start Night goes on the screen.
    func startAfterACheck() async throws {
        try await coordinator.prepare()
        try await hearIt()
        try await start()
    }

    func expectNight(_ isRunning: Bool, _ when: Comment) async {
        #expect(await coordinator.isNightRunning == isRunning, when)
        #expect((engine.ceiling != nil) == isRunning, when)
    }

    /// Whether the study sound can be started through the gate. Leaves nothing playing.
    func studySoundStarts() async -> Bool {
        do {
            try await coordinator.studySound.start(signature: sigA, mode: .alone)
        } catch {
            #expect(player.playing == nil, "the study sound was refused, but plays")
            return false
        }
        #expect(player.playing == sigA, "the study sound was started, but doesn't play")
        await coordinator.studySound.stop()
        return true
    }
}

/// Time that passes only when the test says so.
private final class TestTime: Sendable {
    private let passed = Mutex(Duration.zero)
    private let start = ContinuousClock.now
    var now: ContinuousClock.Instant { start + passed.withLock { $0 } }
    func pass(_ time: Duration) { passed.withLock { $0 += time } }
}

/// Lets other tasks reach the point where they wait, where no step shows it.
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(20))
}

private actor Microphone {
    private(set) var isAllowed: Bool
    init(_ isAllowed: Bool) { self.isAllowed = isAllowed }
    func set(_ isAllowed: Bool) { self.isAllowed = isAllowed }
}

private actor Steps {
    private(set) var all: [String] = []
    func add(_ step: String) { all.append(step) }
    func clear() { all = [] }
}

/// Stops a call halfway until the test lets it go on.
actor Hold {
    private var arrived = false
    private var isOpen: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var watching: [CheckedContinuation<Void, Never>] = []

    /// A hold that isn't armed lets every call pass until `arm()`.
    init(isArmed: Bool = true) { isOpen = !isArmed }
    func arm() { isOpen = false }

    func wait() async {
        if isOpen { return }
        arrived = true
        for watcher in watching { watcher.resume() }
        watching = []
        await withCheckedContinuation { waiting.append($0) }
    }
    func untilSomeoneWaits() async {
        if !arrived { await withCheckedContinuation { watching.append($0) } }
    }
    func open() {
        isOpen = true
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
}

private struct LoggedPlayer: StudySoundPlayer {
    let base: FakeStudySoundPlayer
    let steps: Steps
    let hold: Hold?
    let stopHold: Hold?
    var isPlaying: Bool { get async { await base.isPlaying } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await steps.add("study start")
        await hold?.wait()
        try await base.start(signature: signature, mode: mode)
    }
    func stop() async {
        await steps.add("study stop")
        await stopHold?.wait()
        await base.stop()
    }
}

private struct LoggedCheck: HearingCheck {
    let base: FakeHearingCheck
    let steps: Steps
    let hold: Hold?
    let heardHold: Hold?
    let cancelHold: Hold?
    func begin(signature: SignatureID, source: SoundSource) async throws {
        await steps.add("check begin")
        await hold?.wait()
        try await base.begin(signature: signature, source: source)
    }
    func heard() async throws -> DBFS {
        let level = try await base.heard()
        await heardHold?.wait()
        return level
    }
    func cancel() async {
        await steps.add("check cancel")
        await cancelHold?.wait()
        await base.cancel()
    }
}

private struct LoggedEngine: NightAudioEngine {
    let base: FakeNightAudioEngine
    let steps: Steps
    let hold: Hold?
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        await steps.add("night begin")
        await hold?.wait()
        try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
    }
    func play(signature: SignatureID, level: DBFS) async throws {
        try await base.play(signature: signature, level: level)
    }
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        try await base.lowerCeiling(byDecibels: decibels)
    }
    func stopCues() async { await base.stopCues() }
    func endNight() async {
        await steps.add("night end")
        await base.endNight()
    }
    func events() -> AsyncStream<AudioEvent> { base.events() }
    func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
}

@Test(.timeLimit(.minutes(1))) func aNewCoordinatorMakesNoSound() async {
    let bench = Bench()
    await bench.expectNight(false, "after creating it")
    #expect(await bench.steps.all == [])
    #expect(bench.engine.calls == [])
}

@Test(.timeLimit(.minutes(1))) func aNightStartsAndEnds() async throws {
    let bench = Bench()
    try await bench.startAfterACheck()
    await bench.expectNight(true, "after the start")
    #expect(
        bench.engine.calls.contains(
            .beginNight(source: .earbuds, noiseLevel: quiet, ceiling: ceiling)))
    #expect(bench.engine.played == [])
    await bench.coordinator.endNight()
    await bench.expectNight(false, "after the end")
}

@Test(.timeLimit(.minutes(1))) func withoutTheMicrophoneNothingChanges() async throws {
    let bench = Bench(microphone: false)
    try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    await bench.steps.clear()
    await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
        try await bench.coordinator.prepare()
    }
    #expect(await bench.steps.all == [])
    #expect(bench.player.playing == sigA)
    #expect(await bench.studySoundStarts())

    // The user allows it in Settings and tries again.
    await bench.microphone.set(true)
    try await bench.startAfterACheck()
    await bench.expectNight(true, "after allowing the microphone")
}

@Test(.timeLimit(.minutes(1))) func theStudySoundIsRefusedFromPrepareUntilTheEnd() async throws {
    let bench = Bench()
    try await bench.coordinator.studySound.start(signature: sigA, mode: .overMusic)
    #expect(await bench.coordinator.studySound.isPlaying)
    try await bench.coordinator.prepare()
    #expect(bench.player.playing == nil)
    #expect(!(await bench.studySoundStarts()), "before the check")
    try await bench.hearIt()
    try await bench.start()
    #expect(!(await bench.studySoundStarts()), "during the night")
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    await bench.coordinator.endNight()
    #expect(bench.player.playing == nil, "nothing starts by itself")
    #expect(await bench.studySoundStarts(), "after the night")
}

@Test(.timeLimit(.minutes(1))) func leavingStartNightAllowsTheStudySound() async throws {
    let bench = Bench()
    try await bench.coordinator.prepare()
    try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    await bench.coordinator.leave()
    #expect(bench.check.sounding == nil)
    #expect(bench.player.playing == nil, "nothing starts by itself")
    #expect(await bench.studySoundStarts())
    await bench.expectNight(false, "after leaving")
}

/// A late call from a screen that is closing must not end the night, or let another sound in.
@Test(.timeLimit(.minutes(1))) func leavingDoesNothingToARunningNight() async throws {
    let bench = Bench()
    try await bench.startAfterACheck()
    await bench.coordinator.leave()
    await bench.expectNight(true, "after a late leave")
    #expect(!(await bench.studySoundStarts()))
}

@Test(.timeLimit(.minutes(1))) func aStudySoundOnItsWayEndsInSilence() async throws {
    let hold = Hold()
    let bench = Bench(playerStart: hold)
    let late = Task { [coordinator = bench.coordinator] in
        try await coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    await hold.untilSomeoneWaits()
    let prepared = Task { [coordinator = bench.coordinator] in try await coordinator.prepare() }
    // Whether `prepare` waits for the start or not, nothing may play once both are done.
    await settle()
    await hold.open()
    try await prepared.value
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await late.value }
    #expect(bench.player.playing == nil)
}

@Test(.timeLimit(.minutes(1))) func otherSoundsStopBeforeTheNightBegins() async throws {
    let bench = Bench()
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    // Past the gates, so that only the start itself can end them.
    try await bench.check.begin(signature: sigA, source: .earbuds)
    try await bench.player.start(signature: sigA, mode: .alone)
    await bench.steps.clear()
    try await bench.start()
    #expect(bench.check.sounding == nil)
    #expect(bench.player.playing == nil)
    let steps = await bench.steps.all
    let begin = try #require(steps.firstIndex(of: "night begin"))
    #expect(steps[..<begin].contains("check cancel"), "\(steps)")
    #expect(steps[..<begin].contains("study stop"), "\(steps)")
    let calls = bench.engine.calls
    let began = try #require(
        calls.firstIndex(of: .beginNight(source: .earbuds, noiseLevel: quiet, ceiling: ceiling)))
    #expect(calls[..<began].contains(.events), "\(calls)")
    #expect(calls[..<began].contains(.micLevels), "\(calls)")
}

@Test(.timeLimit(.minutes(1))) func aRefusedStartCanBeRepeated() async throws {
    let bench = Bench()
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    bench.engine.send(.routeChanged)
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await bench.start() }
    await bench.expectNight(false, "after a refused start")
    // `endNight` finishes the streams that were opened for the night.
    #expect(bench.engine.calls.last == .endNight)
    #expect(!(await bench.studySoundStarts()), "the check comes again")
    try await bench.hearIt()
    try await bench.start()
    await bench.expectNight(true, "after a new check")
}

@Test(.timeLimit(.minutes(1))) func aNewStartEndsTheNightThatRuns() async throws {
    let bench = Bench()
    try await bench.startAfterACheck()
    await bench.steps.clear()
    try await bench.coordinator.prepare()
    await bench.expectNight(false, "after preparing again")
    #expect(await bench.steps.all.contains("night end"))
    #expect(!(await bench.studySoundStarts()))
    try await bench.startAfterACheck()
    await bench.expectNight(true, "after the second start")
}

@Test(.timeLimit(.minutes(1))) func endingAlwaysReachesTheEngine() async throws {
    let bench = Bench()
    await bench.coordinator.endNight()
    #expect(bench.engine.calls == [.endNight])
    try await bench.startAfterACheck()
    await bench.coordinator.endNight()
    await bench.coordinator.endNight()
    #expect(bench.engine.calls.suffix(2) == [.endNight, .endNight])
    await bench.expectNight(false, "after two ends")
}

@Test(.timeLimit(.minutes(1)), arguments: ["prepare", "night"])
func aLoopWaitingForHeadphonesIsOver(_ step: String) async throws {
    let bench = Bench()
    if step == "night" {
        try await bench.coordinator.prepare()
        try await bench.hearIt()
    }
    try await bench.player.start(signature: sigA, mode: .alone)
    bench.player.switchHeadphones()
    if step == "night" { try await bench.start() } else { try await bench.coordinator.prepare() }
    bench.player.resumeInOtherHeadphones()
    #expect(bench.player.playing == nil)
}

@Test(.timeLimit(.minutes(1))) func anEndDuringTheStartLeavesNoNight() async throws {
    let hold = Hold()
    let bench = Bench(nightStart: hold)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    let start = Task { try await bench.start() }
    await hold.untilSomeoneWaits()
    let end = Task { await bench.coordinator.endNight() }
    // The engine may already play the noise, so End doesn't wait for the start to return.
    while !bench.engine.calls.contains(.endNight) {
        try Task.checkCancellation()
        await Task.yield()
    }
    await hold.open()
    await end.value
    _ = await start.result
    await bench.expectNight(false, "after End was tapped during Start")
    #expect(await bench.studySoundStarts())
}

@Test(.timeLimit(.minutes(1))) func twoTapsOnStartAreOneNight() async throws {
    let hold = Hold()
    let bench = Bench(nightStart: hold)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    let first = Task { try await bench.start() }
    await hold.untilSomeoneWaits()
    let second = Task { try await bench.start() }
    await settle()
    await hold.open()
    _ = await (first.result, second.result)
    await bench.expectNight(true, "after two taps")
    #expect(!(await bench.studySoundStarts()))
    await bench.coordinator.endNight()
    await bench.expectNight(false, "after one end")
}

// MARK: Round 2: only tonight's own hearing check counts, and none sounds during a night

@Test(.timeLimit(.minutes(1))) func aHearingCheckRunsOnlyWhileStartNightIsOpen() async throws {
    let bench = Bench()
    func expectRefused(_ when: Comment) async {
        await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed, when) {
            try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        }
        #expect(bench.check.sounding == nil, when)
    }
    await expectRefused("before Start Night")
    try await bench.startAfterACheck()
    await expectRefused("during the night")
    await bench.expectNight(true, "after a refused check")
    await bench.coordinator.endNight()
    await expectRefused("after the night")
    try await bench.coordinator.prepare()
    await bench.coordinator.leave()
    await expectRefused("after leaving")
}

@Test(.timeLimit(.minutes(1))) func aCheckDuringTheStartIsRefused() async throws {
    let hold = Hold()
    let bench = Bench(nightStart: hold)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    let start = Task { try await bench.start() }
    await hold.untilSomeoneWaits()
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
        try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    }
    await hold.open()
    try await start.value
    #expect(bench.check.sounding == nil)
}

@Test(.timeLimit(.minutes(1))) func aCheckOnItsWayEndsInSilence() async throws {
    let hold = Hold()
    let bench = Bench(checkBegin: hold)
    try await bench.coordinator.prepare()
    let late = Task { [coordinator = bench.coordinator] in
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    }
    await hold.untilSomeoneWaits()
    let left = Task { await bench.coordinator.leave() }
    await settle()
    await hold.open()
    await left.value
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) { try await late.value }
    #expect(bench.check.sounding == nil)
}

@Test(.timeLimit(.minutes(1)), arguments: ["none", "not answered", "used", "before", "again"])
func withoutALevelFromThisStartNightThereIsNoNight(_ check: String) async throws {
    let bench = Bench()
    try await bench.coordinator.prepare()
    switch check {
    case "not answered":
        try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    case "used":
        try await bench.hearIt()
        struct Broken: Error {}
        bench.engine.failNext(with: Broken())
        await #expect(throws: Broken.self) { try await bench.start() }
    case "before":
        try await bench.hearIt()
        try await bench.coordinator.prepare()
    case "again":
        try await bench.hearIt()
        try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        await bench.coordinator.hearingCheck.cancel()
    default: break
    }
    let calls = (bench.engine.calls, bench.check.calls)
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await bench.start() }
    #expect(bench.engine.calls == calls.0, "a start without a level touches nothing")
    #expect(bench.check.calls == calls.1, "a start without a level touches nothing")
    await bench.expectNight(false, "without a level")
    try await bench.hearIt()
    try await bench.start()
    await bench.expectNight(true, "after a new check")
}

@Test(.timeLimit(.minutes(1))) func theNightGetsTheChecksOwnLevelAndSource() async throws {
    let bench = Bench()
    let source = SoundSource.speaker(distanceMeters: 2)
    try await bench.coordinator.prepare()
    try await bench.coordinator.hearingCheck.begin(signature: sigA, source: source)
    _ = try await bench.coordinator.hearingCheck.heard()
    try await bench.start()
    let begin = FakeNightAudioEngine.Call.beginNight(
        source: source, noiseLevel: quiet, ceiling: ceiling)
    #expect(bench.engine.calls.contains(begin))
}

/// The user goes back, or the screen closes, before the night has begun. No screen would show it.
@Test(.timeLimit(.minutes(1)), arguments: ["leave", "cancel", "both"])
func goingBackDuringTheStartLeavesNoNight(_ way: String) async throws {
    let hold = Hold()
    let bench = Bench(nightStart: hold)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    let start = Task { try await bench.start() }
    await hold.untilSomeoneWaits()
    if way != "leave" { start.cancel() }
    let left = Task { if way != "cancel" { await bench.coordinator.leave() } }
    await settle()
    if way != "cancel" {
        // The engine may already play the noise, so leaving doesn't wait for the start to return.
        while !bench.engine.calls.contains(.endNight) {
            try Task.checkCancellation()
            await Task.yield()
        }
    }
    #expect(!(await bench.studySoundStarts()), "the start isn't over yet")
    await hold.open()
    await left.value
    await #expect(throws: CancellationError.self) { try await start.value }
    await bench.expectNight(false, "after going back")
    #expect(bench.engine.calls.last == .endNight)
    await bench.coordinator.leave()
    #expect(await bench.studySoundStarts())
}

@Test(.timeLimit(.minutes(1))) func aCancelledPrepareChangesNothing() async throws {
    let bench = Bench()
    try await bench.coordinator.studySound.start(signature: sigA, mode: .alone)
    let prepared = Task {
        while !Task.isCancelled { await Task.yield() }
        try await bench.coordinator.prepare()
    }
    prepared.cancel()
    await #expect(throws: CancellationError.self) { try await prepared.value }
    #expect(bench.player.playing == sigA)
    #expect(await bench.studySoundStarts())
}

@Test(.timeLimit(.minutes(1))) func aRefusedPrepareAlwaysClosesStartNight() async throws {
    let bench = Bench()
    try await bench.coordinator.prepare()
    try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    await bench.microphone.set(false)
    await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
        try await bench.coordinator.prepare()
    }
    #expect(bench.check.sounding == nil)
    #expect(await bench.studySoundStarts())
}

// MARK: Task 9c: a level grows old, and nothing starts after someone went back

@Test(.timeLimit(.minutes(1)), arguments: [29, 31, 24 * 60])
func aLevelCountsForHalfAnHour(_ minutes: Int) async throws {
    let time = TestTime()
    let bench = Bench(time: time)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    time.pass(.seconds(minutes * 60))
    if minutes > 30 {
        let calls = bench.engine.calls
        await #expect(throws: NightAudioError.hearingCheckNeeded) { try await bench.start() }
        #expect(bench.engine.calls == calls, "a start with an old level touches nothing")
        await bench.expectNight(false, "with an old level")
        try await bench.hearIt()
    }
    try await bench.start()
    await bench.expectNight(true, "with a fresh level")
}

/// The answer to a check from before the second `prepare` arrives after it.
@Test(.timeLimit(.minutes(1))) func aLateAnswerDoesNotCount() async throws {
    let hold = Hold()
    let bench = Bench(checkHeard: hold)
    try await bench.coordinator.prepare()
    try await bench.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    let late = Task { [coordinator = bench.coordinator] in
        _ = try await coordinator.hearingCheck.heard()
    }
    await hold.untilSomeoneWaits()
    await bench.steps.clear()
    let again = Task { try await bench.coordinator.prepare() }
    while !(await bench.steps.all.contains("check cancel")) {
        try Task.checkCancellation()
        await Task.yield()
    }
    await hold.open()
    try await again.value
    await #expect(throws: (any Error).self) { try await late.value }
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await bench.start() }
    await bench.expectNight(false, "with a late answer")
}

/// The start has its turn, but hasn't reached the engine.
@Test(.timeLimit(.minutes(1)), arguments: ["end", "leave", "cancel"], ["check", "study sound"])
func afterGoingBackTheEngineIsNotStarted(_ way: String, _ held: String) async throws {
    let hold = Hold(isArmed: false)
    let bench =
        held == "check" ? Bench(checkCancel: hold) : Bench(playerStop: hold)
    try await bench.coordinator.prepare()
    try await bench.hearIt()
    await hold.arm()
    let start = Task { try await bench.start() }
    await hold.untilSomeoneWaits()
    if way == "cancel" { start.cancel() }
    let back = Task {
        if way == "end" { await bench.coordinator.endNight() }
        if way == "leave" { await bench.coordinator.leave() }
    }
    if way == "end" {
        while !(await bench.steps.all.contains("night end")) {
            try Task.checkCancellation()
            await Task.yield()
        }
    }
    if way == "leave" { await settle() }
    await hold.open()
    await back.value
    await #expect(throws: CancellationError.self) { try await start.value }
    #expect(!(await bench.steps.all.contains("night begin")), "the noise must not start")
    await bench.expectNight(false, "after going back")
    if way == "cancel" {
        // Start Night is still open.
        try await bench.hearIt()
        try await bench.start()
        await bench.expectNight(true, "after a new check")
    } else {
        #expect(await bench.studySoundStarts())
    }
}

@Test(.timeLimit(.minutes(1))) func cancelledCallsDuringANightLeaveItAlone() async throws {
    let bench = Bench()
    try await bench.startAfterACheck()
    let start = Task {
        while !Task.isCancelled { await Task.yield() }
        try await bench.start()
    }
    start.cancel()
    // Not a cancellation: its caller would think that no night runs.
    await #expect(throws: NightAudioError.alreadyRunning) { try await start.value }
    let prepared = Task {
        while !Task.isCancelled { await Task.yield() }
        try await bench.coordinator.prepare()
    }
    prepared.cancel()
    await #expect(throws: CancellationError.self) { try await prepared.value }
    await bench.expectNight(true, "after cancelled calls")
}
