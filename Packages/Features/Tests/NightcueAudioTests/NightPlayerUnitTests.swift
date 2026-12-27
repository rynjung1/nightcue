import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// What the acceptance tests of the night don't ask: calls that meet, and what the owner does in between.
@Suite(.serialized) struct NightPlayerUnitTests {
    private let hardware = BenchHardware()
    private let owner: AudioOwner
    private let check: HearingFade
    private let study: StudyLoop
    private let night: NightPlayer
    private let first = SignatureID(rawValue: "sig-01")
    private static let cable = AudioOutput(type: "Headphones", id: "cable")
    private static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")

    init() async throws {
        owner = AudioOwner(hardware: hardware)
        check = HearingFade(owner: owner)
        study = StudyLoop(owner: owner)
        night = NightPlayer(owner: owner)
        try await StudyLimitUnitTests.waitForFreeThreads()
    }

    private func answerACheck() async throws {
        try await check.begin(signature: first, source: .earbuds)
        _ = try await check.heard()
    }
    private func begin(noise: Double = -160) async throws {
        try await night.beginNight(
            source: .earbuds, noiseLevel: DBFS(value: noise), ceiling: DBFS(value: -40))
    }
    private func beginning() -> Task<Bool, Never> {
        CallThread.call { [night] in
            (try? await night.beginNight(
                source: .earbuds, noiseLevel: DBFS(value: -40), ceiling: DBFS(value: -40))) != nil
        }
    }
    private func play() async throws {
        try await night.play(signature: first, level: DBFS(value: -40))
    }
    private func moveSound(to output: AudioOutput) {
        hardware.state.withLock { $0.outputs = [output] }
    }

    // MARK: Whether a check still counts

    /// The outputs were others for a while, but the reading that found it comes after the one that found them back.
    @Test func aLateReadingStillCountsAsAChange() async throws {
        try await answerACheck()
        let old = Gate()
        moveSound(to: Self.cable)
        hardware.state.withLock { $0.duringLook = { old.hold() } }
        let telling = CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
        await old.isReached()
        moveSound(to: Self.earbuds)
        hardware.send(.outputsMayHaveChanged)
        old.open()
        await telling.value
        await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
    }

    /// The level is right for where it was heard, but the night would play elsewhere.
    @Test func aChangeWhileATapIsAnsweredCounts() async throws {
        try await check.begin(signature: first, source: .earbuds)
        hardware.state.withLock {
            $0.duringLook = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.cable] }
                hardware.send(.outputsMayHaveChanged)
            }
        }
        _ = try await check.heard()
        moveSound(to: Self.earbuds)
        await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
        try await answerACheck()
        try await begin()
    }

    /// No notice says so, and `beginNight` finds it out itself.
    @Test func aSilentChangeIsFound() async throws {
        try await answerACheck()
        moveSound(to: Self.cable)
        let activations = hardware.state.withLock { $0.activations }
        await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
        #expect(hardware.state.withLock { $0.activations } == activations)
    }

    // MARK: Beginning

    /// "If it throws, nothing plays."
    @Test func aRefusedNightEndsTheStudySound() async throws {
        try await answerACheck()
        try await study.start(signature: first, mode: .overMusic)
        await #expect(throws: NightAudioError.invalidLevel) { try await begin(noise: .nan) }
        #expect(await !study.isPlaying)
        try await hardware.waitUntilOff()
        #expect(hardware.isOff)
        try await study.start(signature: first, mode: .overMusic)
        #expect(await study.isPlaying)
    }

    /// The caller hears why, and not that the night was ended.
    @Test func theReasonOfIOSIsPassedOn() async throws {
        try await answerACheck()
        for _ in 0..<20 {
            hardware.state.withLock { $0.activationError = CocoaError(.featureUnsupported) }
            await #expect(throws: CocoaError.self) { try await begin() }
        }
        hardware.state.withLock { $0.activationError = nil }
        try await begin()
    }

    /// The engine asks, stands still, and comes back while iOS is still starting it. The noise is over by then.
    @Test func aStandstillDuringTheBeginRefusesTheNight() async throws {
        try await answerACheck()
        hardware.state.withLock {
            $0.duringPlay = { [hardware] in
                while hardware.state.withLock({ $0.frames }) < 960 {
                    Thread.sleep(forTimeInterval: 0.001)
                }
                hardware.state.withLock { $0.isStalled = true }
                Thread.sleep(forTimeInterval: AudioOwner.longestStall + 0.2)
                hardware.state.withLock { $0.isStalled = false }
            }
        }
        await #expect(throws: AudioRefusal.silentEngine) { try await begin(noise: -40) }
        #expect(hardware.isOff)
        await #expect(throws: NightAudioError.notRunning) { try await play() }
        hardware.state.withLock { $0.duringPlay = nil }
        try await begin(noise: -40)
        #expect(hardware.peak() > 0)
    }

    /// Its `begin` hangs in iOS, and hears at once that it is over.
    @Test func aNightEndsACheckOnItsWay() async throws {
        try await answerACheck()
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let late = CallThread.call { [check, first] in
            do {
                try await check.begin(signature: first, source: .earbuds)
                return false
            } catch { return error as? HearingCheckError == .notRunning }
        }
        await gate.isReached()
        let next = beginning()
        #expect(await late.value)
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        #expect(await next.value)
        #expect(hardware.state.withLock { !$0.hadTwoEngines })
    }

    @Test func aBeginWithoutOutputsGivesUp() async throws {
        try await answerACheck()
        let look = Gate()
        hardware.state.withLock { $0.duringLook = { look.hold() } }
        await expectEnd(within: 2) {
            await #expect(throws: AudioRefusal.tooSlow) { try await begin() }
        }
        look.open()
        try await begin()
    }

    @Test func aCancelledTaskEndsItsNight() async throws {
        try await answerACheck()
        hardware.forgetSounds()
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = beginning()
        await gate.isReached()
        begin.cancel()
        #expect(await !begin.value)
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        try await hardware.waitUntilOff()
        #expect(hardware.isOff && hardware.loudest == 0)
        await #expect(throws: NightAudioError.notRunning) { try await play() }
        try await self.begin()
    }

    /// The old one still hangs in its clean-up, and must not take the audio from the new one.
    @Test func aNewNightWaitsForTheOldOne() async throws {
        try await answerACheck()
        try await begin()
        let halt = Gate()
        hardware.state.withLock { $0.duringHalt = { halt.hold() } }
        await night.endNight()
        let next = beginning()
        await halt.isReached()
        halt.open()
        #expect(await next.value)
        #expect(hardware.state.withLock { !$0.hadTwoEngines && $0.isActive })
        try await play()
        #expect(hardware.peak() > 0)
    }

    // MARK: Cues

    /// Nothing goes on, but the next cue looks at the outputs itself and sounds.
    @Test func aCueSoundsAfterAStandstill() async throws {
        try await answerACheck()
        try await begin(noise: -40)
        try await play()
        hardware.state.withLock { $0.isStalled = true }
        try await Task.sleep(for: .seconds(AudioOwner.longestStall + 0.2))
        hardware.state.withLock { $0.isStalled = false }
        #expect(hardware.peak() == 0)
        hardware.forgetSounds()
        try await play()
        #expect(hardware.peak() > 0)
    }

    /// Nobody knows where it would sound. That says nothing against the next one.
    @Test func aCueWithoutOutputsIsGivenUp() async throws {
        try await answerACheck()
        try await begin()
        hardware.forgetSounds()
        let look = Gate()
        hardware.state.withLock { $0.duringLook = { look.hold() } }
        await expectEnd(within: 2) {
            await #expect(throws: AudioRefusal.tooSlow) { try await play() }
        }
        look.open()
        #expect(hardware.peak() == 0 && hardware.loudest == 0)
        try await play()
    }

    /// An unknown signature or a bad level takes no turn from a cue that is on its way.
    @Test func aWrongCueEndsNothing() async throws {
        try await answerACheck()
        try await begin()
        hardware.state.withLock { $0.isStalled = true }
        let cue = CallThread.call { [night, first] in
            (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
        }
        await #expect(throws: AudioRefusal.unknownSound) {
            try await night.play(signature: .init(rawValue: "?"), level: DBFS(value: -40))
        }
        await #expect(throws: NightAudioError.invalidLevel) {
            try await night.play(signature: first, level: DBFS(value: 1))
        }
        hardware.state.withLock { $0.isStalled = false }
        #expect(await cue.value)
    }
}
