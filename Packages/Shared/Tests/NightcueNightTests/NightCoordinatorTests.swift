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

    init(player held: HeldPlayer? = nil, check heldCheck: HeldCheck? = nil) {
        check = FakeHearingCheck(levelWhenHeard: ceiling, engine: engine)
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: heldCheck ?? check, studySound: held ?? player,
            microphoneIsAllowed: { [microphone] in await microphone.answer() },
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
        while await hold?.isOn ?? false { await Task.yield() }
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
    var begins: Int { waiting.count }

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
        sounding = nil
    }
    func letOneGo() async {
        while waiting.isEmpty { await Task.yield() }
        waiting.removeFirst().resume()
    }
}

private struct SomeError: Error {}

/// Lets other tasks reach the point where they wait, where no step shows it.
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(20))
}

/// Makes the calls one by one while a `prepare` is still going, so that they queue behind it.
private func whileBusy(
    _ night: Night, _ calls: [@Sendable () async -> Void]
) async {
    let wait = Switch()
    await night.microphone.hold(until: wait)
    let busy = Task { try await night.coordinator.prepare() }
    while !(await night.microphone.isAsked) { await Task.yield() }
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
    while await player.starts < 2 { await Task.yield() }
    let isWaiting = Switch()
    let prepared = Task {
        try await night.coordinator.prepare()
        await isWaiting.turnOff()
    }
    while await player.stops == 0 { await Task.yield() }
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
    await whileBusy(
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
    while await check.begins == 0 { await Task.yield() }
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
    while await check.begins == 0 { await Task.yield() }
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
    while await check.begins == 0 { await Task.yield() }
    let isWaiting = Switch()
    let cancels = await check.cancels
    let left = Task {
        await night.coordinator.leave()
        await isWaiting.turnOff()
    }
    while await check.cancels == cancels { await Task.yield() }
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
