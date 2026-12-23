import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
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

        /// New earbuds are no loss yet: the sound may simply start on them.
        static let beforeTheStart = allCases.filter { $0 != .earbudsNew }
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

    /// Earbuds that drop while the subject changes must not move the new loop to the speaker.
    @Test(arguments: Loss.beforeTheStart) func aLossBetweenTwoLoopsStopsTheNext(loss: Loss)
        async throws
    {
        if loss == .earbudsGone { hardware.change(to: FakeAudioHardware.earbuds) }
        try await player.start(signature: first, mode: .overMusic)
        hardware.onceDuringHalt { cause(loss) }
        await #expect(throws: (any Error).self) {
            try await player.start(signature: second, mode: .overMusic)
        }
        #expect(isSilent)
        #expect(hardware.soundCount == 0)
        #expect(!hardware.isActive)
        try await player.start(signature: second, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [second])
    }

    // In the next two, everything happens inside the first start's activation, so a busy Mac can't bring it
    // too late.

    @Test(arguments: Loss.beforeTheStart) func aLossStopsStartsThatWait(loss: Loss) async throws {
        if loss == .earbudsGone { hardware.change(to: FakeAudioHardware.earbuds) }
        let waiting = Mutex<Task<Bool, Never>?>(nil)
        hardware.onceDuringActivation { [player, second] in
            let start = OwnThread.call {
                (try? await player.start(signature: second, mode: .overMusic)) != nil
            }
            waiting.withLock { $0 = start }
            cause(loss)
        }
        try? await player.start(signature: first, mode: .overMusic)
        let started = await waiting.withLock { $0 }?.value
        #expect(started == false)
        #expect(!hardware.calls.contains(.play))
        #expect(hardware.soundCount == 0)
    }

    /// Whoever stops the sound must not hear it begin.
    @Test(arguments: [false, true]) func aStopCancelsAStartNotYetHeard(claims: Bool) async throws {
        let stopping = Mutex<Task<Void, Never>?>(nil)
        hardware.onceDuringActivation { [player, owner] in
            let stop = OwnThread.call {
                if claims {
                    _ = try? await owner.claim(.night)
                } else {
                    await player.stop()
                }
            }
            stopping.withLock { $0 = stop }
        }
        try? await player.start(signature: first, mode: .overMusic)
        let stop = try #require(stopping.withLock { $0 })
        await stop.value
        #expect(!hardware.calls.contains(.play))
        #expect(!hardware.isActive)
    }

    enum Arrival: CaseIterable { case whileTheOldLoopEnds, duringTheStart, afterTheStart }

    /// iOS moves the sound first and tells the app later. A start in between must not use the speaker.
    @Test(arguments: Arrival.allCases)
    func earbudsLostBeforeTheirNoticeStopTheNextLoop(notice: Arrival) async throws {
        hardware.change(to: FakeAudioHardware.earbuds)
        try await player.start(signature: first, mode: .overMusic)
        hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
        let send: @Sendable () -> Void = { [hardware] in hardware.send(.outputsMayHaveChanged) }
        switch notice {
        case .whileTheOldLoopEnds: hardware.onceDuringHalt(send)
        case .duringTheStart: hardware.onceDuringActivation(send)
        case .afterTheStart: break
        }
        await #expect(throws: (any Error).self) {
            try await player.start(signature: second, mode: .overMusic)
        }
        #expect(isSilent)
        send()
        #expect(isSilent)
        #expect(hardware.soundCount == 0)
        #expect(!hardware.isActive)
        // Now it is the speaker that is asked for.
        try await player.start(signature: second, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [second])
    }

    /// Nothing played when they went, so nothing moves to the speaker.
    @Test func earbudsRemovedLongAgoStopNothing() async throws {
        hardware.change(to: FakeAudioHardware.earbuds)
        try await player.start(signature: first, mode: .overMusic)
        await player.stop()
        hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
        try await player.start(signature: second, mode: .overMusic)
        #expect(hardware.heard().map(\.signature) == [second])
    }

    /// Halting before the fade is over would click. `stop` says when it silences the sound. After 100 ms the
    /// owner may halt anyway: if the audio thread got no turn until then, that shows nothing, and it is
    /// tried again.
    private func expectAFadeBeforeTheHalt(
        _ stop: (_ begins: @escaping @Sendable () -> Void) async throws -> Void
    ) async throws {
        for _ in 0..<20 {
            let isOver = Atomic(false)
            let begin = Mutex<ContinuousClock.Instant?>(nil)
            let halt = Mutex<(at: ContinuousClock.Instant, rest: [Float])?>(nil)
            hardware.onceDuringHalt { [hardware] in
                let now = ContinuousClock.now
                let rest = hardware.render(seconds: 0.02)
                halt.withLock { $0 = (now, rest) }
            }
            let audioThread = Thread { [hardware] in
                while !isOver.load(ordering: .relaxed) {
                    _ = hardware.render(seconds: 0.005)
                    Thread.sleep(forTimeInterval: 0.002)
                }
            }
            audioThread.qualityOfService = .userInteractive
            audioThread.start()
            defer { isOver.store(true, ordering: .relaxed) }
            try await stop { begin.withLock { $0 = .now } }
            let (haltedAt, rest) = try #require(halt.withLock { $0 })
            if rest.allSatisfy({ $0 == 0 }) { return }
            let start = try #require(begin.withLock { $0 })
            guard haltedAt - start >= .milliseconds(100) else {
                Issue.record("halted before the fade was over")
                return
            }
        }
        Issue.record("the sound was never silent at the halt")
    }

    /// The engine already sounds, but its start hasn't returned.
    @Test func aStartCutShortAlsoFades() async throws {
        try await expectAFadeBeforeTheHalt { begins in
            hardware.change(to: FakeAudioHardware.speaker)
            hardware.whilePlayRuns { [hardware] in
                _ = hardware.render(seconds: 0.5)
                begins()
                hardware.change(to: FakeAudioHardware.earbuds)
            }
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
        }
    }

    @Test func aStopFadesBeforeItHalts() async throws {
        try await expectAFadeBeforeTheHalt { begins in
            try await player.start(signature: first, mode: .overMusic)
            _ = hardware.render(seconds: 0.5)
            begins()
            await player.stop()
        }
    }

    /// A check can end by itself and be ended by its caller too. The second must not free the next one.
    @Test func anOldClaimFreesNothing() async throws {
        let old = try await owner.claim(.hearingCheck)
        await owner.release(old)
        let new = try await owner.claim(.hearingCheck)
        await owner.release(old)
        await #expect(throws: (any Error).self) {
            try await player.start(signature: first, mode: .overMusic)
        }
        await owner.release(new)
        try await player.start(signature: first, mode: .overMusic)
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
        let claim = try await owner.claim(use)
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
        await owner.release(claim)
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
