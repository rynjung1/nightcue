import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

private let quiet = DBFS(value: -50)
private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let sigB = SignatureID(rawValue: "sig-02")

private struct Night: Sendable {
    let engine = FakeNightAudioEngine()
    let check: FakeHearingCheck
    let player = FakeStudySoundPlayer()
    let microphone = Switch()
    let coordinator: NightCoordinator
    let time = TestTime()
    let clock = FakeClock(now: Date(timeIntervalSince1970: 1_750_000_000))
    let planner = FakeNightPlanner(
        plan: NightPlan(
            night: .distantPast, cued: [], uncuedControl: nil, isAdaptationNight: false,
            controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800,
            ceiling: ceiling))
    let data = StudyLog()

    init(player held: HeldPlayer? = nil, check heldCheck: HeldCheck? = nil, zone: String = "UTC") {
        check = FakeHearingCheck(levelWhenHeard: ceiling, engine: engine)
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: heldCheck ?? check, studySound: held ?? player,
            microphoneIsAllowed: { [microphone] in await microphone.answer() },
            studyData: StudyData(
                settle: { [data] in try await data.settle() },
                usableSessions: { [data] in try await data.read(from: $0, to: $1) },
                subjects: FakeSubjectStore(), nights: FakeNightLogStore()),
            planner: planner, maxCueTime: { 1_800 }, clock: clock,
            sleepMemory: SleepMemory(load: { nil }, save: { _ in }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) },
            calendar: { sampleCalendar(zone) },
            now: { [time] in time.now })
    }

    func start() async throws {
        try await coordinator.startNight(noiseLevel: quiet)
    }

    func hearIt() async throws {
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
    }

    func begin() async throws {
        try await coordinator.prepare()
        try await hearIt()
        try await start()
    }

    var nights: Int {
        engine.calls.count {
            if case .beginNight = $0 { true } else { false }
        }
    }
}

private func sampleCalendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
    return calendar
}

/// The study data, with something that the test does while it is settled or read.
private actor StudyLog {
    var sessions: [StudySession] = []
    private(set) var settled = 0
    private var onSettle: @Sendable () async throws -> Void = {}
    private var onRead: @Sendable () async throws -> Void = {}

    func set(_ sessions: [StudySession]) { self.sessions = sessions }
    func whenSettling(_ act: @escaping @Sendable () async throws -> Void) { onSettle = act }
    func whenReading(_ act: @escaping @Sendable () async throws -> Void) { onRead = act }
    func settle() async throws {
        settled += 1
        try await onSettle()
    }
    private(set) var days: [ClosedRange<Date>] = []
    func read(from: Date, to: Date) async throws -> [StudySession] {
        days.append(from...to)
        try await onRead()
        return sessions
    }
}

/// Time that passes only when the test says so.
private final class TestTime: Sendable {
    private let passed = Mutex(Duration.zero)
    private let start = ContinuousClock.now
    var now: ContinuousClock.Instant { start + passed.withLock { $0 } }
    func pass(minutes: Int) { passed.withLock { $0 += .seconds(minutes * 60) } }
}

private actor Switch {
    private(set) var isOn = true
    func turnOff() { isOn = false }

    private(set) var isAsked = false
    private var hold: Switch?
    func hold(until off: Switch) { hold = off }
    func answer() async -> Bool {
        isAsked = hold != nil
        while await hold?.isOn ?? false, !Task.isCancelled { await Task.yield() }
        hold = nil
        return isOn
    }
}

/// A player whose starts wait until the test lets them go on, all at once.
private actor HeldPlayer: StudySoundPlayer {
    private(set) var isPlaying = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var stops = 0
    var starts: Int { waiting.count }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await withCheckedContinuation { waiting.append($0) }
        isPlaying = true
    }
    func stop() async {
        stops += 1
        isPlaying = false
    }
    func letGo() {
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
}

/// A check whose `begin` waits until the test lets it go on. Its level tells which source it plays on.
private actor HeldCheck: HearingCheck {
    private(set) var sounding: SoundSource?
    private(set) var cancels = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var onCancel: @Sendable () async -> Void = {}
    var begins: Int { waiting.count }
    func whenCancelled(_ act: @escaping @Sendable () async -> Void) { onCancel = act }

    func begin(signature: SignatureID, source: SoundSource) async throws {
        await withCheckedContinuation { waiting.append($0) }
        sounding = source
    }
    func heard() async throws -> DBFS {
        guard let source = sounding else { throw HearingCheckError.notRunning }
        sounding = nil
        return DBFS(value: source == .earbuds ? -60 : -30)
    }
    func cancel() async {
        cancels += 1
        await onCancel()
        sounding = nil
    }
    func letOneGo() async {
        while waiting.isEmpty, !Task.isCancelled { await Task.yield() }
        if !waiting.isEmpty { waiting.removeFirst().resume() }
    }
}

private struct SomeError: Error {}

/// Waits for a step of another task. A time limit only cancels the test, so every wait must look for that.
private func waitUntil(_ isTrue: () async -> Bool) async throws {
    while !(await isTrue()) {
        try Task.checkCancellation()
        await Task.yield()
    }
}

/// Lets other tasks reach the point where they wait, where no step shows it.
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(20))
}

/// Makes the calls one by one while a `prepare` is still going, so that they queue behind it.
private func whileBusy(
    _ night: Night, _ calls: [@Sendable () async -> Void]
) async throws {
    let wait = Switch()
    await night.microphone.hold(until: wait)
    let busy = Task { try await night.coordinator.prepare() }
    try await waitUntil { await night.microphone.isAsked }
    var queued: [Task<Void, Never>] = []
    for call in calls {
        queued.append(Task { await call() })
        await settle()
    }
    await wait.turnOff()
    _ = await busy.result
    for call in queued { await call.value }
}

/// The ceiling belongs to the night before, and nobody has asked for the microphone.
@Test(arguments: ["new", "ended", "left"])
func aStartWithoutPreparingIsRefused(_ before: String) async throws {
    let night = Night()
    if before == "ended" {
        try await night.begin()
        await night.coordinator.endNight()
    } else if before == "left" {
        try await night.coordinator.prepare()
        await night.coordinator.leave()
    }
    let nights = night.nights
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await night.start() }
    #expect(night.nights == nights)
    #expect(night.player.playing == sigA)
    #expect(!(await night.coordinator.isNightRunning))
}

@Test func aSecondStartLeavesTheNightAlone() async throws {
    let night = Night()
    try await night.begin()
    try await night.engine.play(signature: sigA, level: ceiling)
    let calls = night.engine.calls
    await #expect(throws: NightAudioError.alreadyRunning) { try await night.start() }
    #expect(night.engine.calls == calls)
    #expect(night.engine.soundingLevel == ceiling)
    #expect(await night.coordinator.isNightRunning)
}

@Test func aLostMicrophoneEndsTheOldNightAndAllowsStudying() async throws {
    let night = Night()
    try await night.begin()
    await night.microphone.turnOff()
    await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
        try await night.coordinator.prepare()
    }
    #expect(night.engine.ceiling == nil)
    #expect(!(await night.coordinator.isNightRunning))
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
    await #expect(throws: NightAudioError.hearingCheckNeeded) { try await night.start() }
}

@Test func endingDuringTheCheckSilencesItBeforeStudying() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
    await night.coordinator.endNight()
    #expect(night.check.sounding == nil)
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
}

@Test(.timeLimit(.minutes(1))) func streamsOfOthersFinishAfterARefusedStart() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    let levels = night.engine.micLevels()
    night.engine.failNext(with: SomeError())
    await #expect(throws: SomeError.self) { try await night.start() }
    for await _ in levels {}
    #expect(!(await night.coordinator.isNightRunning))
    try await night.hearIt()
    try await night.start()
    #expect(await night.coordinator.isNightRunning)
}

@Test func theGatePassesEverythingOnWhileItIsOpen() async throws {
    let night = Night()
    let gate = night.coordinator.studySound
    try await gate.start(signature: sigA, mode: .alone)
    try await gate.start(signature: sigB, mode: .overMusic)
    #expect(await gate.isPlaying)
    await gate.stop()
    #expect(!(await gate.isPlaying))
    night.player.failNext(with: SomeError())
    await #expect(throws: SomeError.self) { try await gate.start(signature: sigA, mode: .alone) }
    #expect(
        night.player.calls == [
            .start(signature: sigA, mode: .alone), .start(signature: sigB, mode: .overMusic), .stop,
            .start(signature: sigA, mode: .alone),
        ])
}

/// Two starts wait for headphones when Start Night opens. Neither may be heard in the check.
@Test(.timeLimit(.minutes(1))) func prepareWaitsForEveryStartOnItsWay() async throws {
    let player = HeldPlayer()
    let night = Night(player: player)
    let starts = [sigA, sigB].map { signature in
        Task { [coordinator = night.coordinator] in
            try await coordinator.studySound.start(signature: signature, mode: .alone)
        }
    }
    try await waitUntil { await player.starts == 2 }
    let isWaiting = Switch()
    let prepared = Task {
        try await night.coordinator.prepare()
        await isWaiting.turnOff()
    }
    try await waitUntil { await player.stops > 0 }
    await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
        try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
    await settle()
    #expect(await isWaiting.isOn, "prepare was done before the starts were")
    await player.letGo()
    try await prepared.value
    #expect(!(await player.isPlaying))
    for start in starts {
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await start.value }
    }
}

/// Many taps at once, in no fixed order: what the coordinator says is always what the engine does.
@Test(.timeLimit(.minutes(1)), arguments: 0..<50)
func theCoordinatorAndTheEngineAgree(_ round: Int) async throws {
    let night = Night()
    await withTaskGroup(of: Void.self) { group in
        for step in 0..<12 {
            group.addTask {
                switch (step * 7 + round) % 6 {
                case 0: try? await night.coordinator.prepare()
                case 1, 2: try? await night.start()
                case 3: try? await night.hearIt()
                case 4: await night.coordinator.leave()
                default: await night.coordinator.endNight()
                }
            }
        }
    }
    let isRunning = await night.coordinator.isNightRunning
    #expect(isRunning == (night.engine.ceiling != nil))
    if isRunning {
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
            try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
        }
    }
    await night.coordinator.endNight()
    #expect(night.engine.ceiling == nil)
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
}

/// Tapped, but not begun: another call is still going when the user goes back or ends.
@Test(.timeLimit(.minutes(1)), arguments: ["leave", "end"])
func aStartThatWaitsForItsTurnIsGivenUpToo(_ way: String) async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await whileBusy(
        night,
        [
            { await #expect(throws: CancellationError.self) { try await night.start() } },
            {
                if way == "leave" {
                    await night.coordinator.leave()
                } else {
                    await night.coordinator.endNight()
                }
            },
        ])
    #expect(night.nights == 0)
    #expect(!(await night.coordinator.isNightRunning))
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
}

/// A dismissal counts only for starts before it.
@Test func aNightCanStartAfterAnEarlierOneWasLeftAndEnded() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    await night.coordinator.leave()
    await night.coordinator.endNight()
    try await night.begin()
    #expect(await night.coordinator.isNightRunning)
}

/// A level from the earbuds is no ceiling for a speaker.
@Test(.timeLimit(.minutes(1))) func twoChecksAtOnceNeverMixLevelAndSource() async throws {
    let check = HeldCheck()
    let night = Night(check: check)
    let speaker = SoundSource.speaker(distanceMeters: 2)
    try await night.coordinator.prepare()
    let hearing = night.coordinator.hearingCheck
    let first = Task { try await hearing.begin(signature: sigA, source: .earbuds) }
    try await waitUntil { await check.begins > 0 }
    let second = Task { try await hearing.begin(signature: sigA, source: speaker) }
    await settle()
    #expect(await check.begins == 1)
    await check.letOneGo()
    try await first.value
    await check.letOneGo()
    try await second.value
    #expect(try await hearing.heard() == DBFS(value: -30))
    try await night.start()
    let begin = FakeNightAudioEngine.Call.beginNight(
        source: speaker, noiseLevel: quiet, ceiling: DBFS(value: -30))
    #expect(night.engine.calls.contains(begin))
}

@Test(.timeLimit(.minutes(1))) func cancellingACheckOnItsWaySilencesIt() async throws {
    let check = HeldCheck()
    let night = Night(check: check)
    try await night.coordinator.prepare()
    let hearing = night.coordinator.hearingCheck
    let begin = Task { try await hearing.begin(signature: sigA, source: .earbuds) }
    try await waitUntil { await check.begins > 0 }
    await hearing.cancel()
    await check.letOneGo()
    await #expect(throws: CancellationError.self) { try await begin.value }
    #expect(await check.sounding == nil)
}

/// The screen of the check cancels when it closes, after the answer.
@Test func cancellingAfterTheAnswerKeepsTheLevel() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    await night.coordinator.hearingCheck.cancel()
    try await night.start()
    #expect(night.engine.ceiling == ceiling)
}

@Test(.timeLimit(.minutes(1))) func aStartCancelledBeforeItsTurnTouchesNothing() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    let start = Task {
        while !Task.isCancelled { await Task.yield() }
        try await night.start()
    }
    start.cancel()
    await #expect(throws: CancellationError.self) { try await start.value }
    #expect(night.nights == 0)
    try await night.start()
    #expect(await night.coordinator.isNightRunning)
}

/// The study sound is allowed after `leave`, so the check must be silent by then.
@Test(.timeLimit(.minutes(1))) func leavingWaitsForACheckOnItsWay() async throws {
    let check = HeldCheck()
    let night = Night(check: check)
    try await night.coordinator.prepare()
    let hearing = night.coordinator.hearingCheck
    let begin = Task { try await hearing.begin(signature: sigA, source: .earbuds) }
    try await waitUntil { await check.begins > 0 }
    let isWaiting = Switch()
    let cancels = await check.cancels
    let left = Task {
        await night.coordinator.leave()
        await isWaiting.turnOff()
    }
    try await waitUntil { await check.cancels > cancels }
    await settle()
    #expect(await isWaiting.isOn)
    await check.letOneGo()
    await left.value
    #expect(await check.sounding == nil)
    await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) { try await begin.value }
}

/// The half hour begins with the answer, not with the check, and its last moment still counts.
@Test func aLevelsAgeCountsFromTheAnswer() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    let hearing = night.coordinator.hearingCheck
    try await hearing.begin(signature: sigA, source: .earbuds)
    night.time.pass(minutes: 20)
    _ = try await hearing.heard()
    night.time.pass(minutes: 30)
    try await night.start()
    #expect(night.engine.ceiling == ceiling)
}

/// Every try with an old level is refused, and Start Night stays open for a new check.
@Test func anOldLevelStaysOld() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    night.time.pass(minutes: 31)
    for _ in 0..<2 {
        await #expect(throws: NightAudioError.hearingCheckNeeded) { try await night.start() }
    }
    #expect(night.nights == 0)
    try await night.hearIt()
    night.time.pass(minutes: 1)
    try await night.start()
    #expect(await night.coordinator.isNightRunning)
}

// MARK: The study data

@Test func noCheckBeginsBeforeTheDataIsRead() async throws {
    let night = Night()
    let hearing = night.coordinator.hearingCheck
    let begin: @Sendable () async -> Void = {
        await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
            try await hearing.begin(signature: sigA, source: .earbuds)
        }
    }
    await night.data.whenSettling(begin)
    await night.data.whenReading(begin)
    try await night.coordinator.prepare()
    #expect(night.check.calls.allSatisfy { $0 == .cancel })
    await night.data.whenReading {}
    try await night.hearIt()
}

/// The check took until after 04:00.
@Test func aNewStudyDayBeginsDuringStartNight() async throws {
    let night = Night()
    let four = try #require(
        sampleCalendar("UTC").date(from: DateComponents(year: 2025, month: 6, day: 11, hour: 4)))
    let late = StudySession(
        id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone, start: four,
        end: four + 60, endConfirmed: true)
    var early = late
    early.start = four - 60
    await night.data.set([early, late])
    night.clock.set(four - 1)
    try await night.coordinator.prepare()
    try await night.hearIt()
    night.clock.set(four)
    try await night.start()
    guard case .plan(let date, let sessions, _, _, _)? = night.planner.calls.last else {
        Issue.record("no plan")
        return
    }
    #expect(date == four + 14 * 3_600)
    #expect(sessions == [late])
}

@Test func aSessionWhoseStartIsNoNumberDoesNotCount() async throws {
    let night = Night()
    let session = StudySession(
        id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone,
        start: Date(timeIntervalSince1970: .nan), end: night.clock.now, endConfirmed: true)
    await night.data.set([session])
    try await night.begin()
    guard case .plan(_, let sessions, _, _, _)? = night.planner.calls.last else {
        Issue.record("no plan")
        return
    }
    #expect(sessions.isEmpty)
}

/// The store gives up because the caller did. That says nothing about the data.
@Test(.timeLimit(.minutes(1)), arguments: ["prepare", "start"])
func aCancelledReadIsNoUnreadableData(_ step: String) async throws {
    let night = Night()
    if step == "start" {
        try await night.coordinator.prepare()
        try await night.hearIt()
    }
    let isReading = Switch()
    await night.data.whenReading {
        await isReading.turnOff()
        while !Task.isCancelled { await Task.yield() }
        throw SomeError()
    }
    let call = Task {
        if step == "start" {
            try await night.start()
        } else {
            try await night.coordinator.prepare()
        }
    }
    try await waitUntil { await !isReading.isOn }
    call.cancel()
    await #expect(throws: CancellationError.self) { try await call.value }
    #expect(night.nights == 0)
    await night.data.whenReading {}
    if step == "start" {
        // The level wasn't taken.
        try await night.start()
        #expect(await night.coordinator.isNightRunning)
    } else {
        try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
    }
}

/// Given up while it read, and there is no level either: the caller hears of the first.
@Test(.timeLimit(.minutes(1)), arguments: [true, false])
func aStartGivenUpWhileReadingSaysSo(_ hasLevel: Bool) async throws {
    let night = Night()
    try await night.coordinator.prepare()
    if hasLevel { try await night.hearIt() }
    let isReading = Switch()
    let goOn = Switch()
    await night.data.whenReading {
        await isReading.turnOff()
        while await goOn.isOn, !Task.isCancelled { await Task.yield() }
    }
    let start = Task { try await night.start() }
    try await waitUntil { await !isReading.isOn }
    start.cancel()
    await goOn.turnOff()
    await #expect(throws: CancellationError.self) { try await start.value }
    #expect(night.nights == 0)
    if hasLevel {
        // It wasn't taken yet.
        try await night.start()
        #expect(await night.coordinator.isNightRunning)
    }
}

/// Given up after the plan was made, but before the engine was called.
@Test(.timeLimit(.minutes(1))) func aPlanWithoutANightIsNotShown() async throws {
    let check = HeldCheck()
    let night = Night(check: check)
    try await night.coordinator.prepare()
    let hearing = night.coordinator.hearingCheck
    async let begin: Void = hearing.begin(signature: sigA, source: .earbuds)
    await check.letOneGo()
    try await begin
    _ = try await hearing.heard()
    let isCancelling = Switch()
    let goOn = Switch()
    await check.whenCancelled {
        await isCancelling.turnOff()
        while await goOn.isOn, !Task.isCancelled { await Task.yield() }
    }
    let start = Task { try await night.start() }
    try await waitUntil { await !isCancelling.isOn }
    start.cancel()
    await goOn.turnOff()
    await #expect(throws: CancellationError.self) { try await start.value }
    #expect(await night.coordinator.plan == nil)
    #expect(night.nights == 0)
}

/// Only a start that is going makes `leave` tell the engine.
@Test func aLateLeaveNeverReachesTheEngine() async throws {
    let night = Night()
    try await night.begin()
    let calls = night.engine.calls
    await night.coordinator.leave()
    #expect(night.engine.calls == calls)
    #expect(await night.coordinator.plan != nil)
}

@Test func aNightThatDoesNotBeginHasNoPlan() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    #expect(await night.coordinator.plan == nil)
    night.engine.failNext(with: SomeError())
    await #expect(throws: SomeError.self) { try await night.start() }
    #expect(await night.coordinator.plan == nil)
}

/// Going back while a start still reads: the engine never hears of a beginning.
@Test(.timeLimit(.minutes(1)), arguments: ["end", "leave"])
func goingBackWhileTheStartReads(_ way: String) async throws {
    let night = Night()
    try await night.coordinator.prepare()
    try await night.hearIt()
    let isReading = Switch()
    let goOn = Switch()
    await night.data.whenReading {
        await isReading.turnOff()
        while await goOn.isOn, !Task.isCancelled { await Task.yield() }
    }
    let start = Task { try await night.start() }
    try await waitUntil { await !isReading.isOn }
    let back = Task {
        if way == "end" {
            await night.coordinator.endNight()
        } else {
            await night.coordinator.leave()
        }
    }
    if way == "end" {
        try await waitUntil { night.engine.calls.contains(.endNight) }
    } else {
        await settle()
        #expect(!night.engine.calls.contains(.endNight), "nothing was beginning")
    }
    await goOn.turnOff()
    await back.value
    await #expect(throws: CancellationError.self) { try await start.value }
    #expect(night.nights == 0)
    #expect(await night.coordinator.record == nil)
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
}

/// In Beirut the clocks went from 00:00 to 01:00 on 30 March 2025, so that day begins at 01:00.
@Test(arguments: [(29, 23, 29), (30, 2, 29), (30, 5, 30), (31, 3, 30), (31, 4, 31)])
func aStudyDayWhereMidnightIsSkipped(_ day: Int, _ hour: Int, _ first: Int) async throws {
    let zone = "Asia/Beirut"
    func at(_ day: Int, _ hour: Int) throws -> Date {
        let parts = DateComponents(year: 2025, month: 3, day: day, hour: hour)
        return try #require(sampleCalendar(zone).date(from: parts))
    }
    let skipped = sampleCalendar(zone).startOfDay(for: try at(30, 12))
    try #require(sampleCalendar(zone).component(.hour, from: skipped) == 1)
    let night = Night(zone: zone)
    night.clock.set(try at(day, hour))
    try await night.begin()
    let expected = try at(first, 4)...at(first + 1, 4)
    #expect(await night.data.days == [expected, expected])
    #expect(try await night.coordinator.plan?.night == at(first, 18))
}

/// After closing, everything is being deleted: a refused call must not touch the study data any more.
@Test func nothingIsReadOrSettledAfterClosing() async throws {
    let night = Night()
    await night.coordinator.close()
    await #expect(throws: NightCoordinatorError.closed) { try await night.coordinator.prepare() }
    await #expect(throws: NightCoordinatorError.closed) { try await night.start() }
    #expect(await night.data.settled == 0)
    #expect(await night.data.days.isEmpty)
}
