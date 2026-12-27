import AVFAudio
import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

@testable import NightcueAudio

extension StudyPlayerSuites {
    /// Tasks 7 and 7d1: when the study sound may play. On a pretend iPhone with earbuds in.
    /// One after another: some have time limits, which a Mac that runs them all at once can't keep.
    @Suite(.serialized) struct StudySoundTests {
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
            func unplugHeadphones() async {
                hardware.change(to: FakeAudioHardware.speaker)
                // For the clean-up. The sound itself is silent before the notice returns.
                try? await Task.sleep(for: .milliseconds(150))
            }
            func switchHeadphones() async {
                hardware.change(to: FakeAudioHardware.otherEarbuds)
            }
        }

        /// The suite gives each call 3 s, listening included.
        @Test func followsTheContract() async throws {
            try await StudyLimitTests.waitForFreeThreads()
            let violations = await StudySoundPlayerConformance.run { Rig() }
            #expect(violations.isEmpty, "\(violations)")
        }

        @Test func makingItTouchesNothing() {
            #expect(hardware.calls.isEmpty)
        }

        /// Over music: the first level that Ryan heard clearly over Spotify on the iPhone (D14).
        @Test func eachModeHasItsSoftLevel() async throws {
            try await player.start(signature: first, mode: .overMusic)
            let overMusic = try #require(hardware.heard().first).gain
            try await player.start(signature: first, mode: .alone)
            let alone = try #require(hardware.heard().first).gain
            #expect(abs(20 * log10(overMusic) - -5) < 0.1)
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

            /// Other earbuds are no loss: the sound starts on them, or goes on in them.
            static let forGood = allCases.filter { $0 != .earbudsNew }
        }

        private func cause(_ loss: Loss) {
            switch loss {
            case .earbudsGone: hardware.change(to: FakeAudioHardware.speaker)
            case .earbudsNew: hardware.change(to: FakeAudioHardware.otherEarbuds)
            case .call: hardware.send(.interruptionBegan)
            case .engineHalted: hardware.reportHalt()
            case .servicesReset: hardware.send(.servicesReset)
            }
        }

        /// Silent before the notice returns, not some time later: iOS doesn't do it for us.
        @Test(arguments: Loss.forGood) func aLossSilencesAtOnceAndForGood(loss: Loss) async throws {
            try await player.start(signature: first, mode: .overMusic)
            _ = hardware.render(seconds: 0.5)
            cause(loss)
            // Time for a fade, but not on the speaker, where others would hear it.
            let fade = loss == .earbudsGone ? 0 : 481
            #expect(hardware.render(seconds: 0.1).dropFirst(fade).allSatisfy { $0 == 0 })
            hardware.send(.interruptionEnded)
            hardware.change(to: FakeAudioHardware.earbuds)
            // The same ones. For others the loop may still wait, but only for 2 s.
            try await Task.sleep(for: .seconds(2.3))
            #expect(isSilent)
            #expect(
                hardware.soundCount == 0, "the sound is let go, so that nothing can render it again"
            )
            #expect(!hardware.isActive)
            try await player.start(signature: second, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [second])
        }

        @Test(arguments: Loss.allCases) func aLossDuringTheStartStaysSilent(loss: Loss) async throws
        {
            hardware.whilePlayRuns { cause(loss) }
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
            hardware.whilePlayRuns(nil)
            #expect(isSilent)
            #expect(hardware.soundCount == 0)
        }

        /// Earbuds that drop while the subject changes must not move the new loop to the speaker.
        @Test(arguments: [Loss.earbudsGone, .call, .servicesReset])
        func aLossBetweenTwoLoopsStopsTheNext(loss: Loss) async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.onceDuringHalt { cause(loss) }
            await #expect(throws: (any Error).self) {
                try await player.start(signature: second, mode: .overMusic)
            }
            #expect(isSilent)
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
            hardware.change(to: FakeAudioHardware.earbuds)
            try await player.start(signature: second, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [second])
        }

        // In the next two, everything happens inside the first start's activation, so a busy Mac can't bring it
        // too late.

        /// Without `engineHalted`: there is no engine yet.
        @Test(arguments: [Loss.earbudsGone, .call, .servicesReset])
        func aLossStopsStartsThatWait(loss: Loss) async throws {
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
        @Test(arguments: [false, true]) func aStopCancelsAStartNotYetHeard(claims: Bool)
            async throws
        {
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
            hardware.change(to: FakeAudioHardware.earbuds)
            try await player.start(signature: second, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [second])
        }

        /// Nothing played when they were changed, so the next loop simply starts on the new ones.
        @Test func earbudsChangedLongAgoStopNothing() async throws {
            try await player.start(signature: first, mode: .overMusic)
            await player.stop()
            hardware.changeWithoutNotice(to: FakeAudioHardware.otherEarbuds)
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
                hardware.change(to: FakeAudioHardware.earbuds)
                hardware.whilePlayRuns { [hardware] in
                    _ = hardware.render(seconds: 0.5)
                    begins()
                    hardware.change(to: FakeAudioHardware.otherEarbuds)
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

        /// A refused claim leaves nothing behind that would silence the study sound for good.
        @Test func aRefusedClaimBlocksNothing() async throws {
            let claim = try await owner.claim(.night)
            for _ in 0..<2 {
                await #expect(throws: (any Error).self) { try await owner.claim(.hearingCheck) }
            }
            let cancelled = Task { [owner] in try await owner.claim(.hearingCheck) }
            cancelled.cancel()
            await #expect(throws: (any Error).self) { try await cancelled.value }
            await owner.release(claim)
            try await player.start(signature: first, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        /// iOS may report the end of an engine that was replaced long ago.
        @Test func aLateNoticeFromAnOldEngineChangesNothing() async throws {
            try await player.start(signature: first, mode: .overMusic)
            let old = hardware.engine
            try await player.start(signature: second, mode: .overMusic)
            #expect(hardware.engine != old)
            hardware.send(.engineHalted(old))
            #expect(await player.isPlaying)
            #expect(hardware.heard().map(\.signature) == [second])
            hardware.reportHalt()
            #expect(await !player.isPlaying)
            // Until its engine is gone, the fade may still be heard.
            for _ in 0..<200 where hardware.soundCount > 0 {
                try await Task.sleep(for: .milliseconds(5))
            }
            hardware.forgetSounds()
            #expect(isSilent && !hardware.hasSounded)
        }

        /// The new loop has an engine of its own, so the end of the old one is no reason to cancel it.
        @Test func aHaltOfTheOldEngineDoesNotStopTheNextLoop() async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.onceDuringHalt { [hardware] in hardware.reportHalt() }
            try await player.start(signature: second, mode: .overMusic)
            #expect(await player.isPlaying)
            #expect(hardware.heard().map(\.signature) == [second])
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
            hardware.stall()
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

        /// ws1's tracker stops the study sound whenever a session ends, also in the middle of a night. Neither
        /// that nor a refused or cancelled start may touch the engine or the session.
        @Test(arguments: [AudioUse.hearingCheck, .night], [false, true])
        func stopsLeaveACheckOrANightAlone(use: AudioUse, playedBefore: Bool) async throws {
            if playedBefore { try await player.start(signature: first, mode: .overMusic) }
            let claim = try await owner.claim(use)
            let sound = try #require(
                SignatureCatalog.samples(for: second, sampleRate: FakeAudioHardware.rate))
            let position = Mutex(0)
            _ = try hardware.activate(use)
            try hardware.play(1_000) { output in
                let first = position.withLock { count in
                    defer { count += output.count }
                    return count
                }
                for frame in output.indices { output[frame] = sound[(first + frame) % sound.count] }
            }
            let calls = hardware.calls
            await player.stop()
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
            let start = Task { [player, first] in
                try await player.start(signature: first, mode: .overMusic)
            }
            start.cancel()
            await #expect(throws: (any Error).self) { try await start.value }
            await player.stop()
            #expect(await !player.isPlaying)
            // Longer than a clean-up that comes late.
            try await Task.sleep(for: .milliseconds(300))
            #expect(hardware.calls == calls)
            #expect(hardware.isActive)
            let heard = hardware.heard()
            #expect(heard.map(\.signature) == [second])
            #expect(try abs(#require(heard.first).gain - 1) < 0.001 && heard[0].isSteady)
            await #expect(throws: (any Error).self, "it still has the audio") {
                try await owner.claim(use)
            }
            await owner.release(claim)
            _ = try await owner.claim(use)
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
                                    signature: index.isMultiple(of: 2) ? first : second,
                                    mode: .alone)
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

        // MARK: Headphones only (task 7d1, criteria 2 to 5)

        private static func port(_ port: AVAudioSession.Port) -> AudioOutput {
            AudioOutput(type: port.rawValue, id: port.rawValue)
        }

        @Test(arguments: [AVAudioSession.Port.headphones, .bluetoothA2DP, .bluetoothLE, .usbAudio])
        func itPlaysInHeadphones(port: AVAudioSession.Port) async throws {
            hardware.change(to: Self.port(port))
            try await player.start(signature: first, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        /// The last two: an output that iOS may add one day, and earbuds together with the speaker.
        private static let refused: [Set<AudioOutput>] =
            [
                .builtInSpeaker, .builtInReceiver, .airPlay, .HDMI, .carAudio, .lineOut,
                .bluetoothHFP,
            ].map { [port($0)] } + [
                [AudioOutput(type: "Something new", id: "new")],
                [FakeAudioHardware.earbuds, FakeAudioHardware.speaker], [],
            ]

        /// It may wait for up to 3 s. The rest is for a busy Mac.
        @Test(.timeLimit(.minutes(1)), arguments: refused)
        func elsewhereItIsRefusedAndNeverHeard(outputs: Set<AudioOutput>) async throws {
            hardware.changeWithoutNotice(to: outputs)
            let begin = ContinuousClock.now
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
            #expect(ContinuousClock.now - begin < .seconds(6))
            #expect(await !player.isPlaying)
            #expect(!hardware.hasSounded)
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
        }

        /// Calls `start` with the speaker as output, and returns once it waits for headphones.
        private func waitingStart() async throws -> Task<Bool, Never> {
            hardware.change(to: FakeAudioHardware.speaker)
            let start = OwnThread.call { [player, first] in
                (try? await player.start(signature: first, mode: .overMusic)) != nil
            }
            try await Task.sleep(for: .milliseconds(300))
            #expect(await !player.isPlaying)
            return start
        }

        /// AirPods that come over from the iPad. The iPhone may halt the engine for them, which is no reason to
        /// give up.
        @Test(.timeLimit(.minutes(1)), arguments: [false, true])
        func headphonesThatComeInTimeGetTheSound(haltsTheEngine: Bool) async throws {
            let start = try await waitingStart()
            #expect(!hardware.hasSounded, "nothing from the speaker")
            hardware.change(to: FakeAudioHardware.earbuds)
            if haltsTheEngine { hardware.reportHalt() }
            #expect(await start.value)
            #expect(await player.isPlaying)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        /// There for a moment only, so nothing may be heard after they are gone.
        @Test(.timeLimit(.minutes(1))) func headphonesThatDoNotStayGetNothing() async throws {
            let start = try await waitingStart()
            hardware.change(to: FakeAudioHardware.earbuds)
            hardware.change(to: FakeAudioHardware.speaker)
            #expect(await !start.value)
            #expect(!hardware.hasSounded)
            #expect(hardware.soundCount == 0)
        }

        enum EndOfWait: CaseIterable { case stop, claim, call, servicesReset, newStart }

        /// Headphones that come afterwards must not bring back what was given up.
        @Test(.timeLimit(.minutes(1)), arguments: EndOfWait.allCases)
        func theWaitEndsAtOnce(end: EndOfWait) async throws {
            let start = try await waitingStart()
            let begin = ContinuousClock.now
            var next: Task<Bool, Never>?
            switch end {
            case .stop: await player.stop()
            case .claim: _ = try await owner.claim(.night)
            case .call: hardware.send(.interruptionBegan)
            case .servicesReset: hardware.send(.servicesReset)
            case .newStart:
                next = OwnThread.call { [player, second] in
                    (try? await player.start(signature: second, mode: .overMusic)) != nil
                }
            }
            #expect(await !start.value)
            #expect(ContinuousClock.now - begin < .seconds(1.5), "not only after the whole wait")
            hardware.change(to: FakeAudioHardware.earbuds)
            if let next {
                #expect(await next.value)
                #expect(hardware.heard().map(\.signature) == [second])
            } else {
                try await Task.sleep(for: .seconds(1))
                #expect(!hardware.hasSounded)
                #expect(hardware.soundCount == 0)
            }
        }

        /// Those that were there at the call are lost, so it doesn't wait for new ones.
        @Test func headphonesLostDuringTheStartEndItAtOnce() async throws {
            hardware.onceDuringActivation { [hardware] in
                hardware.change(to: FakeAudioHardware.speaker)
            }
            let begin = ContinuousClock.now
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
            #expect(ContinuousClock.now - begin < .seconds(1.5))
            #expect(!hardware.hasSounded)
        }

        /// Nobody waits for it any more, so nobody would stop it.
        @Test(.timeLimit(.minutes(1))) func aCancelledStartIsNeverHeard() async throws {
            hardware.change(to: FakeAudioHardware.speaker)
            let start = Task { [player, first] in
                try await player.start(signature: first, mode: .overMusic)
            }
            try await Task.sleep(for: .milliseconds(300))
            start.cancel()
            hardware.change(to: FakeAudioHardware.earbuds)
            await #expect(throws: (any Error).self) { try await start.value }
            try await Task.sleep(for: .seconds(1))
            #expect(!hardware.hasSounded)
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
        }

        // MARK: Other headphones (task 7d2)

        enum Move: CaseIterable { case atOnce, overTheSpeaker, overNothing, haltFirst, haltAfter }

        /// Returns once the output is in the other earbuds. Nothing may be heard on the way.
        private func move(_ move: Move) async throws {
            if move == .haltFirst { hardware.reportHalt() }
            if move == .overTheSpeaker {
                hardware.change(to: FakeAudioHardware.speaker)
                hardware.forgetSounds()
                try await Task.sleep(for: .milliseconds(300))
                #expect(!hardware.hasSounded, "nothing from the speaker")
            }
            if move == .overNothing {
                // Without an output iOS may also refuse to activate the session.
                hardware.refuse(activation: true)
                hardware.changeWithoutNotice(to: Set())
                hardware.send(.outputsMayHaveChanged)
                try await Task.sleep(for: .milliseconds(300))
                hardware.refuse()
            }
            hardware.change(to: FakeAudioHardware.otherEarbuds)
            if move == .haltAfter { hardware.reportHalt() }
        }

        /// 2 s are allowed. The rest is for a busy Mac.
        @Test(.timeLimit(.minutes(1)), arguments: Move.allCases)
        func theLoopGoesOnInOtherHeadphones(move: Move) async throws {
            try await player.start(signature: first, mode: .overMusic)
            let gain = try #require(hardware.heard().first).gain
            let begin = ContinuousClock.now
            try await self.move(move)
            #expect(await !player.isPlaying)
            while await !player.isPlaying, ContinuousClock.now - begin < .seconds(4) {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(ContinuousClock.now - begin < .seconds(2.3))
            let heard = hardware.heard()
            #expect(heard.map(\.signature) == [first])
            #expect(heard.first?.isSteady == true)
            #expect(try abs(#require(heard.first).gain - gain) < 0.001)
            #expect(hardware.soundCount == 1)
        }

        /// Until then a lost loop may still fade out, and that counts as sound.
        private func untilTheFirstEngineHalts() async throws {
            for _ in 0..<400 where hardware.haltedAt == nil {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(hardware.haltedAt != nil)
        }

        /// Bluetooth and USB loudspeakers look like headphones, and nobody asked for the sound there: one may be
        /// connected when wired earbuds are pulled out, or sit in the dock that the iPhone is plugged into.
        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                (AVAudioSession.Port.headphones, AVAudioSession.Port.bluetoothA2DP),
                (.usbAudio, .bluetoothA2DP), (.bluetoothA2DP, .usbAudio), (.headphones, .usbAudio),
            ])
        func itNeverMovesToWhatMayBeALoudspeaker(
            from old: AVAudioSession.Port, to new: AVAudioSession.Port
        ) async throws {
            hardware.change(to: AudioOutput(type: old.rawValue, id: "old"))
            try await player.start(signature: first, mode: .overMusic)
            hardware.change(to: AudioOutput(type: new.rawValue, id: "new"))
            try await untilTheFirstEngineHalts()
            hardware.forgetSounds()
            try await Task.sleep(for: .seconds(2.3))
            #expect(!hardware.hasSounded)
            #expect(await !player.isPlaying)
            #expect(hardware.soundCount == 0)
        }

        @Test(.timeLimit(.minutes(1))) func otherHeadphonesThatComeTooLateGetNothing() async throws
        {
            try await player.start(signature: first, mode: .overMusic)
            hardware.change(to: FakeAudioHardware.speaker)
            hardware.forgetSounds()
            try await Task.sleep(for: .seconds(2.3))
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
            hardware.change(to: FakeAudioHardware.otherEarbuds)
            try await Task.sleep(for: .seconds(1))
            #expect(!hardware.hasSounded)
            #expect(await !player.isPlaying)
        }

        /// Whatever ends the loop also ends its wait, for good.
        @Test(.timeLimit(.minutes(1)), arguments: EndOfWait.allCases)
        func aLoopThatWaitsForOtherHeadphonesCanBeEnded(end: EndOfWait) async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.change(to: FakeAudioHardware.otherEarbuds)
            let begin = ContinuousClock.now
            switch end {
            case .stop: await player.stop()
            case .claim: _ = try await owner.claim(.night)
            case .call: hardware.send(.interruptionBegan)
            case .servicesReset: hardware.send(.servicesReset)
            case .newStart: try await player.start(signature: second, mode: .overMusic)
            }
            #expect(ContinuousClock.now - begin < .seconds(1.5), "not only after the wait")
            try await untilTheFirstEngineHalts()
            hardware.forgetSounds()
            try await Task.sleep(for: .seconds(2.3))
            if end == .newStart {
                #expect(hardware.heard().map(\.signature) == [second])
            } else {
                #expect(!hardware.hasSounded)
                #expect(hardware.soundCount == 0)
                #expect(!hardware.isActive)
            }
        }

        // MARK: isPlaying (task 7d1, criteria 6 and 7)

        /// Whoever asks right after `start` must not get "false" for a sound that is about to begin.
        @Test func startReturnsOnlyOnceTheLoopIsRendered() async throws {
            #expect(await !player.isPlaying)
            for signature in [first, second] {
                try await player.start(signature: signature, mode: .alone)
                #expect(hardware.hasSounded)
                #expect(await player.isPlaying)
            }
            await player.stop()
            #expect(await !player.isPlaying)
        }

        /// An engine that starts but never asks for sound.
        @Test(.timeLimit(.minutes(1))) func aSilentEngineIsNoStart() async throws {
            hardware.stall()
            await #expect(throws: (any Error).self) {
                try await player.start(signature: first, mode: .overMusic)
            }
            #expect(await !player.isPlaying)
            #expect(hardware.soundCount == 0)
            #expect(!hardware.isActive)
        }

        @Test(arguments: Loss.allCases) func afterALossItIsNotPlaying(loss: Loss) async throws {
            try await player.start(signature: first, mode: .overMusic)
            cause(loss)
            // Before anything is cleaned up. Task 7d2 may bring the loop back in other headphones.
            #expect(await !player.isPlaying)
        }

        @Test func itIsNotPlayingOnceTheEngineStopsWithoutANotice() async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.stall()
            try await Task.sleep(for: .milliseconds(700))
            #expect(await !player.isPlaying)
        }

        @Test func itIsNotPlayingOnceTheHeadphonesAreGoneWithoutANotice() async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            #expect(await !player.isPlaying)
        }

        @Test func askingChangesNothing() async throws {
            #expect(await !player.isPlaying)
            #expect(hardware.calls.isEmpty)
            try await player.start(signature: first, mode: .overMusic)
            let calls = hardware.calls
            for _ in 0..<5 { #expect(await player.isPlaying) }
            #expect(hardware.calls == calls)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        // MARK: The pretend iPhone itself

        /// Otherwise the tests above would call them unknown sounds.
        @Test func aSlowFadeAndALoopFromTheMiddleAreRecognised() throws {
            let samples = try #require(
                SignatureCatalog.samples(for: second, sampleRate: FakeAudioHardware.rate))
            for (start, fade) in [(0, 480), (samples.count / 2, 480), (0, 48_000)] {
                _ = try hardware.activate(.study)
                let position = Mutex(0)
                try hardware.play(1) { output in
                    let first = position.withLock { count in
                        defer { count += output.count }
                        return count
                    }
                    for frame in output.indices {
                        let index = first + frame
                        let gain = 0.5 * min(1, Float(index) / Float(fade))
                        output[frame] = samples[(start + index) % samples.count] * gain
                    }
                }
                let heard = hardware.heard()
                #expect(heard.map(\.signature) == [second])
                #expect(heard.first?.isSteady == (fade == 480))
                hardware.halt()
            }
        }
    }
}
