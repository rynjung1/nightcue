import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

@testable import NightcueAudio

/// Task 7: when the study sound may play. On a pretend iPhone.
struct StudySoundTests {
    private let hardware = FakeAudioHardware()
    private let owner: AudioOwner
    private let player: StudyLoop
    private let first = SignatureID(rawValue: "sig-01")
    private let second = SignatureID(rawValue: "sig-02")

    init() {
        owner = AudioOwner(hardware: hardware)
        player = StudyLoop(owner: owner)
    }

    private var isSilent: Bool { hardware.render(seconds: 0.5).allSatisfy { $0 == 0 } }

    private struct Rig: StudySoundRig {
        let hardware = FakeAudioHardware()
        let player: any StudySoundPlayer
        init() { player = StudyLoop(owner: AudioOwner(hardware: hardware)) }
        func playingSignatures() async -> [SignatureID] { hardware.heard().map(\.signature) }
    }

    @Test func followsTheContract() async {
        let violations = await StudySoundPlayerConformance.run { Rig() }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test func makingItTouchesNothing() {
        #expect(hardware.calls.isEmpty)
    }

    /// Over music it has to be louder to be noticed, but both stay soft.
    @Test func eachModeHasItsSoftLevel() async throws {
        try await player.start(signature: first, mode: .overMusic)
        let overMusic = try #require(hardware.heard().first).gain
        try await player.start(signature: first, mode: .alone)
        let alone = try #require(hardware.heard().first).gain
        #expect(abs(20 * log10(overMusic) - -14) < 0.1)
        #expect(abs(20 * log10(alone) - -26) < 0.1)
    }

    /// Two at once would be louder than either.
    @Test func aNewLoopWaitsUntilTheOldOneIsSilent() async throws {
        try await player.start(signature: first, mode: .overMusic)
        _ = hardware.render(seconds: 0.5)
        hardware.whilePlayRuns { [hardware] in
            if hardware.soundCount > 1 { Issue.record("two sounds at once") }
        }
        try await player.start(signature: second, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [second])
    }

    @Test func anUnknownSoundPlaysNothing() async throws {
        try await player.start(signature: first, mode: .alone)
        await #expect(throws: (any Error).self) {
            try await player.start(signature: SignatureID(rawValue: "sig-99"), mode: .alone)
        }
        #expect(isSilent)
    }

    @Test func aFailedStartLeavesNothingRunning() async throws {
        for (activation, play) in [(true, false), (false, true)] {
            hardware.refuse(activation: activation, play: play)
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .alone)
            }
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
        }
        hardware.refuse()
        try await player.start(signature: first, mode: .alone)
        #expect(hardware.heard().map(\.signature) == [first])
    }

    enum Loss: CaseIterable {
        case earbudsGone, earbudsNew, call, engineHalted, servicesReset
    }

    private func cause(_ loss: Loss) {
        switch loss {
        case .earbudsGone: hardware.change(to: FakeAudioHardware.speaker)
        case .earbudsNew: hardware.change(to: FakeAudioHardware.earbuds)
        case .call: hardware.send(.interruptionBegan)
        case .engineHalted: hardware.send(.engineHalted)
        case .servicesReset: hardware.send(.servicesReset)
        }
    }

    /// Silent before the notice returns, not some time later: iOS doesn't do it for us.
    @Test(arguments: Loss.allCases) func aLossSilencesAtOnceAndForGood(loss: Loss) async throws {
        if loss == .earbudsGone { hardware.change(to: FakeAudioHardware.earbuds) }
        try await player.start(signature: first, mode: .overMusic)
        _ = hardware.render(seconds: 0.5)
        cause(loss)
        #expect(hardware.render(seconds: 0.1).dropFirst(481).allSatisfy { $0 == 0 })
        hardware.send(.interruptionEnded)
        hardware.change(to: FakeAudioHardware.earbuds)
        try await Task.sleep(for: .milliseconds(200))
        #expect(isSilent)
        #expect(
            hardware.soundCount == 0, "the sound is let go, so that nothing can render it again")
        #expect(!hardware.isActive)
        try await player.start(signature: second, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [second])
    }

    @Test(arguments: Loss.allCases) func aLossDuringTheStartStaysSilent(loss: Loss) async throws {
        if loss == .earbudsGone { hardware.change(to: FakeAudioHardware.earbuds) }
        hardware.whilePlayRuns { cause(loss) }
        await #expect(throws: (any Error).self) {
            try await player.start(signature: first, mode: .overMusic)
        }
        hardware.whilePlayRuns(nil)
        #expect(isSilent)
        #expect(hardware.soundCount == 0)
    }

    /// For example, our own change of category.
    @Test func aNoticeWithoutAChangeChangesNothing() async throws {
        try await player.start(signature: first, mode: .overMusic)
        hardware.send(.outputsMayHaveChanged)
        hardware.send(.interruptionEnded)
        #expect(hardware.heard().map(\.signature) == [first])
    }

    /// No output renders any more, so a fade could never end.
    @Test(.timeLimit(.minutes(1))) func aStopDoesNotWaitForAHaltedEngine() async throws {
        try await player.start(signature: first, mode: .overMusic)
        _ = hardware.render(seconds: 0.5)
        let start = ContinuousClock.now
        await player.stop()
        #expect(try #require(hardware.haltedAt) - start < .milliseconds(500))
        #expect(hardware.soundCount == 0)
        #expect(!hardware.isActive)
    }

    @Test(arguments: [AudioUse.hearingCheck, .night])
    func aCheckOrANightComesFirst(use: AudioUse) async throws {
        try await player.start(signature: first, mode: .overMusic)
        try await owner.claim(use)
        #expect(hardware.soundCount == 0)
        await #expect(throws: (any Error).self) {
            try await player.start(signature: first, mode: .overMusic)
        }
        #expect(hardware.soundCount == 0)
        // Not the study sound's to end.
        await player.stop()
        await #expect(throws: (any Error).self) {
            try await player.start(signature: first, mode: .overMusic)
        }
        await owner.release(use)
        #expect(hardware.soundCount == 0, "nothing comes back by itself")
        try await player.start(signature: first, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [first])
    }

    @Test func manyCallsAtOnceEndInOrder() async throws {
        for _ in 0..<20 {
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<6 {
                    group.addTask { [player, first, second] in
                        if index.isMultiple(of: 3) {
                            await player.stop()
                        } else {
                            try? await player.start(
                                signature: index.isMultiple(of: 2) ? first : second, mode: .alone)
                        }
                    }
                }
            }
            #expect(hardware.soundCount <= 1)
        }
        await player.stop()
        #expect(hardware.soundCount == 0)
        #expect(isSilent)
    }

    /// These calls can block, and stops must not wait for the main thread.
    @MainActor @Test func theMainThreadNeverWaitsForAudio() async throws {
        try await player.start(signature: first, mode: .overMusic)
        hardware.send(.interruptionBegan)
        try await player.start(signature: second, mode: .alone)
        await player.stop()
        #expect(hardware.mainThreadCalls == 0)
    }
}
