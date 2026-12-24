import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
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

    init(player held: HeldPlayer? = nil) {
        check = FakeHearingCheck(levelWhenHeard: ceiling, engine: engine)
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: check, studySound: held ?? player,
            microphoneIsAllowed: { [microphone] in await microphone.isOn })
    }

    func start() async throws {
        try await coordinator.startNight(source: .earbuds, ceiling: ceiling, noiseLevel: quiet)
    }

    func begin() async throws {
        try await coordinator.prepare()
        try await start()
    }

    var nights: Int {
        engine.calls.count {
            if case .beginNight = $0 { true } else { false }
        }
    }
}

private actor Switch {
    private(set) var isOn = true
    func turnOff() { isOn = false }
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

private struct SomeError: Error {}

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
    try await night.check.begin(signature: sigA, source: .earbuds)
    await night.coordinator.endNight()
    #expect(night.check.sounding == nil)
    try await night.coordinator.studySound.start(signature: sigA, mode: .alone)
}

@Test(.timeLimit(.minutes(1))) func streamsOfOthersFinishAfterARefusedStart() async throws {
    let night = Night()
    try await night.coordinator.prepare()
    let levels = night.engine.micLevels()
    night.engine.failNext(with: SomeError())
    await #expect(throws: SomeError.self) { try await night.start() }
    for await _ in levels {}
    #expect(!(await night.coordinator.isNightRunning))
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
    for _ in 0..<1000 { await Task.yield() }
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
                switch (step * 7 + round) % 5 {
                case 0: try? await night.coordinator.prepare()
                case 1, 2: try? await night.start()
                case 3: await night.coordinator.leave()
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
