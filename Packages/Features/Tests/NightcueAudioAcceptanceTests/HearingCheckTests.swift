import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

@testable import NightcueAudio

extension StudyPlayerSuites {
    /// Task 8a: the hearing check on a pretend iPhone. What it returns becomes the night's ceiling, so a level that
    /// is too high is worse than a check that has to be repeated.
    @Suite(.serialized) struct HearingCheckTests {
        private let hardware = FakeAudioHardware()
        private let owner: AudioOwner
        private let check: HearingFade
        private let study: StudyLoop
        private let first = SignatureID(rawValue: "sig-01")

        init() {
            owner = AudioOwner(hardware: hardware)
            check = HearingFade(owner: owner)
            study = StudyLoop(owner: owner)
        }

        private var isOff: Bool { hardware.soundCount == 0 && !hardware.isActive }

        /// Only the check is real. The suite for checks doesn't use the engine.
        private struct Rig: AudioConformanceRig {
            let hardware = FakeAudioHardware(inRealTime: true)
            let engine: any NightAudioEngine = FakeNightAudioEngine()
            let hearingCheck: any HearingCheck
            init() { hearingCheck = HearingFade(owner: AudioOwner(hardware: hardware)) }

            func soundingHearingCheck() async -> SoundingSound? { await hardware.soundingNow() }
            func changeOutputDevice() async {
                let isOther = hardware.outputs() == [FakeAudioHardware.otherEarbuds]
                hardware.change(
                    to: isOther ? FakeAudioHardware.earbuds : FakeAudioHardware.otherEarbuds)
                await untilHandled()
            }
            func notifyRouteWithoutChange() async {
                hardware.send(.outputsMayHaveChanged)
                await untilHandled()
            }
            func beginInterruption() async {
                hardware.refuse(activation: true)
                hardware.send(.interruptionBegan)
                await untilHandled()
            }
            func endInterruption() async {
                hardware.refuse()
                hardware.send(.interruptionEnded)
                await untilHandled()
            }
            /// For the clean-up.
            private func untilHandled() async { try? await Task.sleep(for: .milliseconds(150)) }

            // Only for engines.
            func soundingCue() async -> SoundingSound? { nil }
            func noiseLevel() async -> DBFS? { nil }
            func feedMicrophone(_ input: MicrophoneInput) async {}
            func passAudioTime(_ seconds: Double) async {}
            func denyMicrophone() async {}
        }

        @Test(.timeLimit(.minutes(5))) func followsTheContract() async throws {
            try await StudyPlayerSuites.StudyLimitTests.waitForFreeThreads()
            let violations = await HearingCheckConformance.run { Rig() }
            let delay = FakeAudioHardware.longestDelay.withLock { $0 }
            #expect(violations.isEmpty, "\(violations); the pretend iPhone was \(delay) s behind")
        }

        // MARK: The rise

        /// The gain of every 10 ms of a check that nobody answers, in dBFS, and nil where the sound itself is too
        /// quiet to tell. With the signature's own loudness around that moment, below its loudest.
        private func rise(
            of signature: SignatureID, _ source: SoundSource
        ) async throws -> [(gain: Double?, own: Double)] {
            try await check.begin(signature: signature, source: source)
            _ = await hardware.recent()
            hardware.stall()
            let (id, samples, first, start) = try #require(await hardware.recent())
            try #require(id == signature)
            var output = start
            while output.count < 150 * 48_000, output.suffix(12_000).contains(where: { $0 != 0 }) {
                output += hardware.render(seconds: 1)
            }
            let own = Self.loudness(of: samples)
            return stride(from: 0, to: output.count - 480, by: 480).map { frame in
                let position = (first + frame) % samples.count
                let piece = output[frame..<frame + 480]
                let gain = Heard.gain(of: piece, samples, at: position)
                let isClear = own[position / 480] > -30 && gain > 0
                return (isClear ? 20 * log10(gain) : nil, own[position / 480])
            }
        }

        /// For every 10 ms of the loop, the RMS of the 100 ms around it, in dB below the loudest.
        private static func loudness(of samples: [Float]) -> [Double] {
            let all = stride(from: 0, to: samples.count, by: 480).map { middle -> Double in
                let sum = (0..<4_800).reduce(0.0) {
                    let index = (middle + 240 - 2_400 + $1 + samples.count) % samples.count
                    return $0 + Double(samples[index]) * Double(samples[index])
                }
                return 10 * log10(max(sum / 4_800, 1e-16))
            }
            let top = all.max() ?? 0
            return all.map { $0 - top }
        }

        /// Every sound that the app has, and both kinds of source.
        @Test(
            .timeLimit(.minutes(3)),
            arguments: SignatureCatalog.subjects + [SignatureCatalog.control],
            [SoundSource.earbuds, .speaker(distanceMeters: 1.5)])
        func itRisesSlowlyAndOnlyWhileTheSoundIsLoud(signature: SignatureID, source: SoundSource)
            async throws
        {
            let curve = try await rise(of: signature, source)
            let known = curve.enumerated().compactMap { index, moment in
                moment.gain.map { (time: Double(index) / 100, gain: $0) }
            }
            let start = try #require(known.first)
            // The first piece is still fading in.
            #expect(start.gain < -79)
            let top = try #require(known.map(\.gain).max())
            #expect(abs(top - -20) < 0.05)
            for (last, next) in zip(known.dropFirst(2), known.dropFirst(3)) {
                // Without the fade at the end.
                guard next.gain > last.gain - 0.02 else { break }
                #expect(next.gain - last.gain <= 5 * (next.time - last.time) + 0.02)
            }
            // From here on somebody may hear it, and a tap comes about a second late.
            let reached = { (level: Double) in known.first { $0.gain >= level }?.time }
            let slow = try #require(reached(-20.1)) - #require(reached(-35))
            #expect(slow >= 14.9 / 1.6)
            #expect(try #require(reached(-20.1)) < 110)
            // In a rest nobody hears it rise. 100 ms at both ends are left to how the rest is found.
            var rest: [Int] = []
            for (index, moment) in curve.enumerated() {
                if moment.own < -13 {
                    rest.append(index)
                    continue
                }
                let inside = rest.dropFirst(10).dropLast(10).compactMap { curve[$0].gain }
                if let low = inside.min(), let high = inside.max(), inside.count > 5, high < -20.1 {
                    #expect(high - low < 0.05, "it rose in a rest at \(Double(index) / 100) s")
                }
                rest = []
            }
        }

        // MARK: Its end

        /// "Across the room" is chosen, but the AirPods are still in. Then it can be heard much earlier, and a rise
        /// that is still fast makes the tap come too late: the level for the night would be too high.
        @Test(.timeLimit(.minutes(1)), arguments: [true, false])
        func headphonesThatAreInSlowItDown(areIn: Bool) async throws {
            if !areIn { hardware.changeWithoutNotice(to: FakeAudioHardware.speaker) }
            let curve = try await rise(of: first, .speaker(distanceMeters: 3))
            let reached = { (level: Double) in curve.firstIndex { ($0.gain ?? -160) >= level } }
            let start = try #require(reached(-64))
            let end = try #require(reached(-50))
            let seconds = Double(end - start) / 100
            #expect(areIn ? seconds >= 13.9 / 1.6 : seconds < 13.9 / 1.6)
        }

        enum End: CaseIterable {
            case cancel, headphonesGone, otherHeadphones, call, engineHalted, servicesReset,
                otherAudio
        }

        @Test(.timeLimit(.minutes(1)), arguments: End.allCases)
        func nothingBringsItBack(end: End) async throws {
            try await check.begin(signature: first, source: .earbuds)
            switch end {
            case .cancel: await check.cancel()
            case .headphonesGone: hardware.change(to: FakeAudioHardware.speaker)
            case .otherHeadphones: hardware.change(to: FakeAudioHardware.otherEarbuds)
            case .call: hardware.send(.interruptionBegan)
            case .engineHalted: hardware.reportHalt()
            case .servicesReset: hardware.send(.servicesReset)
            case .otherAudio:
                hardware.playOtherAudio(true)
                // It may only be found by asking.
                try await Task.sleep(for: .seconds(1))
            }
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            for _ in 0..<200 where !isOff { try await Task.sleep(for: .milliseconds(5)) }
            #expect(isOff)
            hardware.playOtherAudio(false)
            hardware.send(.interruptionEnded)
            hardware.change(to: FakeAudioHardware.earbuds)
            hardware.forgetSounds()
            try await Task.sleep(for: .seconds(1))
            #expect(!hardware.hasSounded)
            #expect(owner.lastCheckedOutputs == nil, "nobody answered")
            // The audio is free again.
            try await study.start(signature: first, mode: .overMusic)
            #expect(await study.isPlaying)
        }

        /// Nobody hears anything, so the level says nothing.
        @Test func aTapWhileTheEngineStandsStillIsRefused() async throws {
            try await check.begin(signature: first, source: .earbuds)
            hardware.stall()
            try await Task.sleep(for: .milliseconds(700))
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(isOff)
        }

        /// Ryan may have put the phone away by then. A check that stood still is over, also if nobody has said so.
        @Test(arguments: [3.0, 6.0]) func aCheckThatStoodStillNeverGoesOn(seconds: Double)
            async throws
        {
            try await check.begin(signature: first, source: .earbuds)
            hardware.stall()
            try await Task.sleep(for: .seconds(seconds))
            hardware.forgetSounds()
            hardware.goOnAfterStall()
            try await Task.sleep(for: .milliseconds(500))
            #expect(!hardware.hasSounded, "not for a moment either")
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(isOff)
        }

        /// If iOS freezes the whole app, nobody can end the check meanwhile. Only the sound's own way out is left.
        @Test func aFrozenCheckIsSilentBeforeAnybodyLooks() async throws {
            try await check.begin(signature: first, source: .earbuds)
            hardware.hang(in: .otherAudio)
            let end = ContinuousClock.now + .seconds(3)
            while !hardware.isHanging, .now < end { try await Task.sleep(for: .milliseconds(5)) }
            try #require(hardware.isHanging, "the watcher stands still")
            hardware.stall()
            try await Task.sleep(for: .milliseconds(1500))
            hardware.forgetSounds()
            hardware.goOnAfterStall()
            try await Task.sleep(for: .milliseconds(300))
            #expect(!hardware.hasSounded)
            hardware.goOn()
            try await Task.sleep(for: .milliseconds(700))
            #expect(isOff)
        }

        /// The last look of `begin` has read "earbuds" and answers late. They are gone by then, and iOS still has time
        /// to say so.
        @Test func anOlderAnswerLetsNoCheckOutWhileANoticeWaits() async throws {
            hardware.whilePlayRuns { [hardware] in hardware.holdNextAnswer() }
            let begin = OwnThread.begin { [check, first] in
                (try? await check.begin(signature: first, source: .earbuds)) != nil
            }
            let end = ContinuousClock.now + .seconds(3)
            while !hardware.isHoldingAnswer, .now < end {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(hardware.isHoldingAnswer)
            hardware.whilePlayRuns(nil)
            hardware.hang(in: .outputs)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            let telling = OwnThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
            while !hardware.isHanging, .now < end { try await Task.sleep(for: .milliseconds(5)) }
            hardware.releaseAnswer()
            #expect(await !begin.value)
            await telling.value
            hardware.goOn()
            try await Task.sleep(for: .milliseconds(300))
            #expect(!hardware.hasSounded)
            #expect(isOff)
        }

        /// iOS moves the sound before it says so.
        @Test func aTapAfterAnUnreportedChangeIsRefused() async throws {
            try await check.begin(signature: first, source: .earbuds)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(owner.lastCheckedOutputs == nil)
            #expect(isOff)
        }

        // MARK: Its start

        /// Over AirPlay or in a car the sound comes late, so the level would be too high. Task 8b.
        @Test(arguments: [
            ["AirPlay"], ["CarAudio"], ["HDMIOutput"], ["BluetoothHFP"], ["SomethingNew"],
            ["Speaker", "BluetoothA2DPOutput"], [],
        ])
        func itPlaysOnlyWhereTheLevelCounts(types: [String]) async throws {
            hardware.changeWithoutNotice(to: Set(types.map { AudioOutput(type: $0, id: $0) }))
            await #expect(throws: HearingCheckRefusal.unsuitableOutput) {
                try await check.begin(signature: first, source: .earbuds)
            }
            #expect(!hardware.hasSounded)
            #expect(isOff)
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            try await study.start(signature: first, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        /// The night's session may send the sound elsewhere. That is no reason to give up, but every later change is.
        @Test func itsOwnActivationMayMoveTheSound() async throws {
            hardware.onceDuringActivation { [hardware] in
                hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
                _ = OwnThread.begin { hardware.send(.outputsMayHaveChanged) }
            }
            try await check.begin(signature: first, source: .earbuds)
            try await Task.sleep(for: .milliseconds(500))
            #expect(hardware.hasSounded)
            #expect(hardware.soundCount == 1)
            hardware.change(to: FakeAudioHardware.earbuds)
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            hardware.forgetSounds()
            try await Task.sleep(for: .milliseconds(300))
            #expect(!hardware.hasSounded)
        }

        enum Told: CaseIterable { case call, servicesReset, earbudsGone }

        /// While our own activation moves the sound, something else happens too. That still counts. Earbuds that are
        /// taken out have a notice of their own.
        @Test(arguments: Told.allCases)
        func whatElseHappensDuringTheActivationEndsIt(told: Told) async throws {
            let notice: AudioNotice =
                switch told {
                case .call: .interruptionBegan
                case .servicesReset: .servicesReset
                case .earbudsGone: .outputIsGone
                }
            hardware.onceDuringActivation { [hardware] in
                hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
                hardware.send(notice)
            }
            do {
                try await check.begin(signature: first, source: .earbuds)
                Issue.record("it began")
            } catch {
                if told == .earbudsGone {
                    #expect(error as? HearingCheckRefusal == .outputsChanged)
                } else {
                    #expect(error as? HearingCheckError == .interrupted)
                }
            }
            try await Task.sleep(for: .milliseconds(300))
            #expect(!hardware.hasSounded)
            #expect(isOff)
            // The audio is free again.
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            try await study.start(signature: first, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [first])
        }

        @Test func itDoesNotStartWhileAnotherAppPlays() async throws {
            hardware.playOtherAudio(true)
            await #expect(throws: HearingCheckError.interrupted) {
                try await check.begin(signature: first, source: .earbuds)
            }
            #expect(!hardware.hasSounded)
            #expect(isOff)
            hardware.playOtherAudio(false)
            try await check.begin(signature: first, source: .earbuds)
            _ = try await check.heard()
        }

        /// iOS doesn't promise to report the end of a call. Then the next check finds out by itself.
        @Test func aCallWhoseEndIsNeverReportedBlocksNoCheck() async throws {
            hardware.refuse(activation: true)
            hardware.send(.interruptionBegan)
            await #expect(throws: HearingCheckError.interrupted) {
                try await check.begin(signature: first, source: .earbuds)
            }
            #expect(!hardware.hasSounded)
            #expect(isOff)
            hardware.refuse()
            try await check.begin(signature: first, source: .earbuds)
            _ = try await check.heard()
        }

        @Test func anUnknownSoundEndsTheRunningCheck() async throws {
            try await check.begin(signature: first, source: .earbuds)
            await #expect(throws: (any Error).self) {
                try await check.begin(signature: SignatureID(rawValue: "none"), source: .earbuds)
            }
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(isOff)
        }

        @Test func itStopsAndRefusesTheStudySound() async throws {
            try await study.start(signature: first, mode: .overMusic)
            try await check.begin(signature: first, source: .earbuds)
            #expect(hardware.soundCount == 1)
            #expect(await !study.isPlaying)
            await #expect(throws: (any Error).self) {
                try await study.start(signature: first, mode: .overMusic)
            }
            // ws1's tracker does this whenever a session ends.
            await study.stop()
            #expect(hardware.soundCount == 1)
            _ = try await check.heard()
            try await study.start(signature: first, mode: .overMusic)
        }

        /// iOS is slow to tell the outputs, the check is cancelled meanwhile, and a study session begins.
        @Test func aCancelledBeginLeavesALaterLoopAlone() async throws {
            hardware.holdNextAnswer()
            let begin = OwnThread.begin { [check, first] in
                (try? await check.begin(signature: first, source: .earbuds)) != nil
            }
            let end = ContinuousClock.now + .seconds(2)
            while !hardware.isHoldingAnswer, .now < end {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(hardware.isHoldingAnswer)
            await check.cancel()
            try await study.start(signature: first, mode: .overMusic)
            hardware.releaseAnswer()
            #expect(await !begin.value)
            try await Task.sleep(for: .milliseconds(300))
            #expect(hardware.heard().map(\.signature) == [first])
            #expect(await study.isPlaying)
        }

        /// End Night and the study sound would wait for a call that never returns.
        @Test(.timeLimit(.minutes(1))) func afterACancelNothingHangs() async throws {
            hardware.onceDuringActivation { Thread.sleep(forTimeInterval: 0.4) }
            let begin = Task { [check, first] in
                try await check.begin(signature: first, source: .earbuds)
            }
            try await Task.sleep(for: .milliseconds(100))
            let start = ContinuousClock.now
            await check.cancel()
            await #expect(throws: (any Error).self) { try await begin.value }
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(ContinuousClock.now - start < .seconds(1.5))
            #expect(!hardware.hasSounded)
            #expect(isOff)
        }

        // MARK: What the night needs

        /// A night asks for a new check if the outputs aren't those of the last answered one.
        @Test func onlyAnAnswerCounts() async throws {
            #expect(owner.lastCheckedOutputs == nil)
            try await check.begin(signature: first, source: .earbuds)
            await check.cancel()
            #expect(owner.lastCheckedOutputs == nil)
            try await check.begin(signature: first, source: .earbuds)
            _ = try await check.heard()
            #expect(owner.lastCheckedOutputs == [FakeAudioHardware.earbuds])
            try await check.begin(signature: first, source: .earbuds)
            await check.cancel()
            #expect(owner.lastCheckedOutputs == [FakeAudioHardware.earbuds])
        }
    }
}
