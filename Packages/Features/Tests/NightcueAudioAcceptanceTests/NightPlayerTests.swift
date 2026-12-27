import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

@testable import NightcueAudio

extension StudyPlayerSuites {
    /// Task 9b: a night on a pretend iPhone with earbuds in. Whatever goes wrong, it must be silent rather than loud.
    /// Most nights have noise at -160, which is silence, so that whatever is heard is a cue.
    @Suite(.serialized) struct NightPlayerTests {
        private let hardware = FakeAudioHardware()
        private let owner: AudioOwner
        private let check: HearingFade
        private let study: StudyLoop
        private let night: NightPlayer
        private let first = SignatureID(rawValue: "sig-01")
        private let second = SignatureID(rawValue: "sig-02")
        private static let silence = -160.0

        init() {
            owner = AudioOwner(hardware: hardware)
            check = HearingFade(owner: owner)
            study = StudyLoop(owner: owner)
            night = NightPlayer(owner: owner)
        }

        private var isOff: Bool { hardware.soundCount == 0 && !hardware.isActive }

        private func untilOff() async throws {
            for _ in 0..<300 where !isOff { try await Task.sleep(for: .milliseconds(5)) }
            #expect(isOff)
        }

        private func until(_ condition: () -> Bool) async throws {
            let end = ContinuousClock.now + .seconds(3)
            while !condition(), .now < end { try await Task.sleep(for: .milliseconds(2)) }
            try #require(condition())
        }

        private func answerACheck() async throws {
            try await check.begin(signature: first, source: .earbuds)
            _ = try await check.heard()
        }

        private func begin(noise: Double = silence, ceiling: Double = -40) async throws {
            try await night.beginNight(
                source: .earbuds, noiseLevel: DBFS(value: noise), ceiling: DBFS(value: ceiling))
        }

        private func play(_ signature: SignatureID? = nil, _ level: Double = -40) async throws {
            try await night.play(signature: signature ?? first, level: DBFS(value: level))
        }

        /// How loud the rest of a cue gets, as a gain of the signature. A little less if its loudest moment is over.
        private func loudestGain(_ signature: SignatureID) throws -> Double {
            let rate = FakeAudioHardware.rate
            let samples = try #require(SignatureCatalog.samples(for: signature, sampleRate: rate))
            let own = samples.prefix(Int(5 * rate)).map(abs).max() ?? 0
            let heard = hardware.render(seconds: 5).map(abs).max() ?? 0
            return heard > 0 ? 20 * log10(Double(heard / own)) : -160
        }

        /// Nothing more than the fade of 10 ms, and then silence for good.
        private func expectSilence(_ comment: Comment? = nil) async throws {
            _ = hardware.render(seconds: 0.01)
            hardware.forgetSounds()
            _ = hardware.render(seconds: 0.5)
            try await Task.sleep(for: .milliseconds(100))
            #expect(!hardware.hasSounded, comment)
        }

        // MARK: Begin

        @Test func itEndsTheStudySoundAndPlaysItsNoise() async throws {
            try await answerACheck()
            try await study.start(signature: first, mode: .overMusic)
            try await begin(noise: -10)
            #expect(await !study.isPlaying)
            #expect(hardware.calls.contains(.activate(.night)))
            #expect(hardware.soundCount == 1)
            _ = hardware.render(seconds: 0.1)
            let noise = hardware.render(seconds: 10).map { Double($0) * Double($0) }
            let level = 10 * log10(noise.reduce(0, +) / Double(noise.count))
            #expect(level < -29.9 && level > -36)
            #expect(hardware.mainThreadCalls == 0)
        }

        @Test func badNightsAreRefusedInOrder() async throws {
            await #expect(throws: NightAudioError.hearingCheckNeeded) {
                try await begin(noise: .nan)
            }
            try await answerACheck()
            for bad in [Double.nan, .infinity, -.infinity, 0.1] {
                await #expect(throws: NightAudioError.invalidLevel) { try await begin(noise: bad) }
                await #expect(throws: NightAudioError.invalidLevel) {
                    try await begin(ceiling: bad)
                }
            }
            await #expect(throws: NightAudioError.notRunning) { try await play() }
            try await untilOff()
            try await begin()
            try await play()
            await #expect(throws: NightAudioError.alreadyRunning) { try await begin(ceiling: .nan) }
            #expect(try loudestGain(first) > -45, "the night and its cue go on")
        }

        @Test func aSecondBeginIsRefusedWhileTheFirstIsOnItsWay() async throws {
            try await answerACheck()
            hardware.hang(in: .activate)
            let one = OwnThread.begin { [night] in
                (try? await night.beginNight(
                    source: .earbuds, noiseLevel: DBFS(value: -40), ceiling: DBFS(value: -40)))
                    != nil
            }
            try await until { hardware.isHanging }
            await #expect(throws: NightAudioError.alreadyRunning) { try await begin() }
            hardware.goOn()
            #expect(await one.value)
            try await play()
        }

        enum Failure: CaseIterable { case activation, engine, call }

        @Test(arguments: Failure.allCases) func aBeginThatFailsLeavesNothing(failure: Failure)
            async throws
        {
            try await answerACheck()
            switch failure {
            case .activation: hardware.refuse(activation: true)
            case .engine: hardware.refuse(play: true)
            case .call:
                hardware.onceDuringActivation { [hardware] in hardware.send(.interruptionBegan) }
            }
            await #expect(throws: (any Error).self) { try await begin(noise: -40) }
            try await untilOff()
            await #expect(throws: NightAudioError.notRunning) { try await play() }
            hardware.refuse()
            try await study.start(signature: first, mode: .overMusic)
            #expect(await study.isPlaying)
        }

        @Test func itGivesUpWhenThePhoneHangs() async throws {
            try await answerACheck()
            hardware.forgetSounds()
            hardware.hang(in: .activate)
            let start = ContinuousClock.now
            await #expect(throws: (any Error).self) { try await begin(noise: -40) }
            #expect(.now - start < .seconds(5.5))
            hardware.goOn()
            try await untilOff()
            #expect(!hardware.hasSounded)
            await #expect(throws: NightAudioError.notRunning) { try await play() }
        }

        /// The one before was answered, so the night may begin.
        @Test func aNightEndsACheckThatRuns() async throws {
            try await answerACheck()
            try await check.begin(signature: first, source: .earbuds)
            try await begin()
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            #expect(hardware.soundCount == 1)
            try await play()
            #expect(try loudestGain(first) > -45)
        }

        @Test func aCheckThatNobodyAnsweredEndsWithARefusal() async throws {
            try await check.begin(signature: first, source: .earbuds)
            await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            try await untilOff()
        }

        /// The night was asked for first.
        @Test func aCheckDuringABeginIsRefused() async throws {
            try await answerACheck()
            hardware.hang(in: .outputs, once: true)
            let beginning = OwnThread.begin { [night] in
                (try? await night.beginNight(
                    source: .earbuds, noiseLevel: DBFS(value: Self.silence),
                    ceiling: DBFS(value: -40))) != nil
            }
            try await until { hardware.isHanging }
            await #expect(throws: (any Error).self) {
                try await check.begin(signature: first, source: .earbuds)
            }
            hardware.goOn()
            #expect(await beginning.value)
            try await play()
        }

        /// Its number must be known by then.
        @Test func anEngineThatHaltsDuringItsStartIsNoticed() async throws {
            try await answerACheck()
            hardware.whilePlayRuns { [hardware] in hardware.reportHalt() }
            await #expect(throws: (any Error).self) { try await begin(noise: -40) }
            hardware.whilePlayRuns(nil)
            try await untilOff()
        }

        @Test func lateNewsOfAnOldEngineDoesNothing() async throws {
            try await answerACheck()
            try await begin()
            let old = hardware.engine
            await night.endNight()
            try await begin()
            hardware.send(.engineHalted(old))
            try await play()
        }

        /// The app calls from there.
        @MainActor @Test func noCallKeepsTheMainThread() async throws {
            try await answerACheck()
            try await begin()
            try await play()
            _ = try await night.lowerCeiling(byDecibels: 1)
            await night.stopCues()
            hardware.send(.outputsMayHaveChanged)
            await night.endNight()
            #expect(hardware.mainThreadCalls == 0)
        }

        // MARK: A new check

        enum Change: CaseIterable { case other, thereAndBack, gone, unanswered }

        private func make(_ change: Change) async {
            let isOther = hardware.outputs() == [FakeAudioHardware.otherEarbuds]
            let (now, next) =
                isOther
                ? (FakeAudioHardware.otherEarbuds, FakeAudioHardware.earbuds)
                : (FakeAudioHardware.earbuds, FakeAudioHardware.otherEarbuds)
            switch change {
            case .other: hardware.change(to: next)
            case .thereAndBack:
                hardware.change(to: next)
                hardware.change(to: now)
            // Gone and back before anybody could look.
            case .gone: hardware.send(.outputIsGone)
            case .unanswered:
                hardware.hang(in: .outputs)
                await OwnThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }.value
                hardware.goOn()
            }
        }

        @Test(arguments: Change.allCases, [false, true])
        func everyChangeNeedsANewCheck(change: Change, duringANight: Bool) async throws {
            try await answerACheck()
            if duringANight { try await begin() }
            await make(change)
            await night.endNight()
            await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
            try await check.begin(signature: first, source: .earbuds)
            await check.cancel()
            await #expect(throws: NightAudioError.hearingCheckNeeded, "nobody answered") {
                try await begin()
            }
            try await answerACheck()
            try await begin()
            try await play()
        }

        @Test func ourOwnActivationMustNotMoveTheSound() async throws {
            try await answerACheck()
            hardware.onceDuringActivation { [hardware] in
                hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            }
            hardware.forgetSounds()
            await #expect(throws: NightAudioError.hearingCheckNeeded) {
                try await begin(noise: -40)
            }
            #expect(!hardware.hasSounded)
            try await untilOff()
        }

        /// Without a session of ours iOS names the receiver, and with it the speaker. Nobody has moved anything.
        @Test func speakerAndReceiverAreOnePhone() async throws {
            let receiver = AudioOutput(type: "Receiver", id: "receiver")
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            try await check.begin(signature: first, source: .speaker(distanceMeters: 1))
            _ = try await check.heard()
            hardware.change(to: receiver)
            hardware.onceDuringActivation { [hardware] in
                hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            }
            try await begin()
            try await play()
        }

        @Test func aNotificationWithoutAChangeDoesNothing() async throws {
            try await answerACheck()
            hardware.send(.outputsMayHaveChanged)
            try await begin()
            try await play()
            hardware.send(.outputsMayHaveChanged)
            #expect(try loudestGain(first) > -45)
            try await play()
        }

        /// Another output for a moment, just before the night. The look that saw it answers only once the night has begun.
        @Test func aLateAnswerDisturbsTheNight() async throws {
            _ = try PinkNoise.loop(level: DBFS(value: -40), sampleRate: FakeAudioHardware.rate)
            try await answerACheck()
            let telling = try await holdAChange(to: FakeAudioHardware.otherEarbuds)
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            try? await begin(noise: -40)
            hardware.releaseAnswer()
            await telling.value
            try await expectSilence()
            await #expect(throws: NightAudioError.self) { try await play() }
            await night.endNight()
            await #expect(throws: NightAudioError.hearingCheckNeeded) { try await begin() }
        }

        /// iOS has said that something changed. What it is now, is read already but not told yet.
        private func holdAChange(to output: AudioOutput) async throws -> Task<Void, Never> {
            hardware.changeWithoutNotice(to: output)
            hardware.holdNextAnswer()
            let telling = OwnThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
            try await until { hardware.isHoldingAnswer }
            return telling
        }

        // MARK: Cues

        /// Meanwhile a cue would sound in the new output, at a level for the old one.
        @Test func noCueBeginsWhileANoticeWaits() async throws {
            try await answerACheck()
            try await begin()
            hardware.forgetSounds()
            let telling = try await holdAChange(to: FakeAudioHardware.speaker)
            let cue = OwnThread.begin { [night, first] in
                (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
            }
            try await Task.sleep(for: .milliseconds(100))
            hardware.releaseAnswer()
            await telling.value
            #expect(await !cue.value)
            #expect(!hardware.hasSounded)
        }

        /// The outputs are the old ones again when the cue looks. Only the answer that is still on its way tells that they
        /// were others for a moment.
        @Test func aCueWaitsForAnOlderAnswer() async throws {
            try await answerACheck()
            try await begin()
            hardware.forgetSounds()
            let telling = try await holdAChange(to: FakeAudioHardware.otherEarbuds)
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            let cue = OwnThread.begin { [night, first] in
                (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
            }
            try await Task.sleep(for: .milliseconds(100))
            hardware.releaseAnswer()
            await telling.value
            #expect(await !cue.value)
            #expect(!hardware.hasSounded)
        }

        @Test func aNoticeWithoutAChangeOnlyDelaysACue() async throws {
            try await answerACheck()
            try await begin()
            let telling = try await holdAChange(to: FakeAudioHardware.earbuds)
            let cue = OwnThread.begin { [night, first] in
                (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
            }
            try await Task.sleep(for: .milliseconds(50))
            hardware.releaseAnswer()
            await telling.value
            #expect(await cue.value)
        }

        /// iOS moves the sound before it says so, or never says it.
        @Test func aCueFindsAChangeThatNobodyReported() async throws {
            try await answerACheck()
            try await begin()
            hardware.forgetSounds()
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            await #expect(throws: NightAudioError.cuesBlocked) { try await play() }
            #expect(!hardware.hasSounded)
        }

        @Test func cuesSoundAtTheirLevelAndNeverAboveTheCeiling() async throws {
            try await answerACheck()
            try await begin(ceiling: -5)
            for (asked, most) in [(-50.0, -50.0), (0, -20)] {
                try await play(second, asked)
                let gain = try loudestGain(second)
                #expect(gain < most + 0.05 && gain > most - 3)
            }
            try await expectSilence("a cue ends by itself")
            await #expect(throws: NightAudioError.invalidLevel) { try await play(first, .nan) }
            await #expect(throws: (any Error).self) {
                try await play(SignatureID(rawValue: "no such sound"))
            }
        }

        @Test func theCeilingOnlyFalls() async throws {
            await #expect(throws: NightAudioError.notRunning) {
                try await night.lowerCeiling(byDecibels: .nan)
            }
            try await answerACheck()
            try await begin(ceiling: -40)
            for bad in [-1, Double.nan, .infinity] {
                await #expect(throws: NightAudioError.invalidCeilingReduction) {
                    try await night.lowerCeiling(byDecibels: bad)
                }
            }
            try await play(first, -40)
            #expect(abs(try await night.lowerCeiling(byDecibels: 10).value + 50) < 0.001)
            _ = hardware.render(seconds: 0.01)
            #expect(try loudestGain(first) < -49.95)
            hardware.send(.interruptionBegan)
            #expect(abs(try await night.lowerCeiling(byDecibels: 5).value + 55) < 0.001)
            await night.endNight()
            try await begin(ceiling: -40)
            try await play(first, -40)
            #expect(try loudestGain(first) > -43, "the next night has its own ceiling")
        }

        enum Overtaker: CaseIterable { case stop, newerCue, call, end, cancellation }

        /// The engine asks for nothing, so the cue has been handed over and can't begin.
        @Test(arguments: Overtaker.allCases)
        func aCueThatIsOvertakenIsNeverHeard(overtaker: Overtaker) async throws {
            try await answerACheck()
            try await begin()
            hardware.stall()
            hardware.forgetSounds()
            let old = OwnThread.begin { [night, first] in
                (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
            }
            try await Task.sleep(for: .milliseconds(200))
            var newer: Task<Bool, Never>?
            switch overtaker {
            case .stop: await night.stopCues()
            case .newerCue:
                newer = OwnThread.begin { [night, second] in
                    (try? await night.play(signature: second, level: DBFS(value: -160))) != nil
                }
                try await Task.sleep(for: .milliseconds(200))
            case .call: hardware.send(.interruptionBegan)
            case .end: await night.endNight()
            case .cancellation: old.cancel()
            }
            if overtaker == .end {
                hardware.goOnAfterStall()
                try await answerACheck()
                try await begin()
                hardware.forgetSounds()
            }
            hardware.goOnAfterStall()
            #expect(await !old.value)
            if let newer { #expect(await newer.value) }
            _ = hardware.render(seconds: 0.5)
            #expect(!hardware.hasSounded)
        }

        @Test func aCueOnASilentEngineIsGivenUp() async throws {
            try await answerACheck()
            try await begin()
            hardware.stall()
            hardware.forgetSounds()
            let start = ContinuousClock.now
            await #expect(throws: (any Error).self) { try await play() }
            #expect(.now - start < .seconds(3))
            hardware.goOnAfterStall()
            _ = hardware.render(seconds: 0.5)
            #expect(!hardware.hasSounded)
        }

        @Test func aCueThatStoodStillNeverGoesOn() async throws {
            try await answerACheck()
            try await begin()
            try await play()
            hardware.stall()
            try await Task.sleep(for: .milliseconds(1_500))
            hardware.forgetSounds()
            hardware.goOnAfterStall()
            _ = hardware.render(seconds: 0.5)
            #expect(!hardware.hasSounded, "not for a moment either")
        }

        /// iOS froze the app, and nobody knows where the sound would come out by now.
        @Test func theNoiseStaysOffAfterAStandstill() async throws {
            try await answerACheck()
            try await begin(noise: -40)
            hardware.stall()
            try await Task.sleep(for: .milliseconds(1_500))
            hardware.forgetSounds()
            hardware.goOnAfterStall()
            _ = hardware.render(seconds: 0.5)
            #expect(!hardware.hasSounded)
        }

        // MARK: Disturbances

        enum Disturbance: CaseIterable { case change, gone, unanswered, call, reset, halt }

        private func disturb(_ disturbance: Disturbance) async {
            switch disturbance {
            case .change: await make(.other)
            case .gone: await make(.gone)
            case .unanswered: await make(.unanswered)
            case .call: hardware.send(.interruptionBegan)
            case .reset: hardware.send(.servicesReset)
            case .halt: hardware.reportHalt()
            }
        }

        @Test(arguments: Disturbance.allCases)
        func everyDisturbanceSilencesTheNight(disturbance: Disturbance) async throws {
            try await answerACheck()
            try await begin(noise: -40)
            try await play()
            await disturb(disturbance)
            try await expectSilence()
            hardware.send(.interruptionEnded)
            await #expect(throws: NightAudioError.cuesBlocked) { try await play(first, .nan) }
            await #expect(throws: NightAudioError.alreadyRunning) { try await begin() }
            _ = try await night.lowerCeiling(byDecibels: 1)
            try await expectSilence("neither the noise nor a cue comes back")
            await night.endNight()
            try await untilOff()
            try await answerACheck()
            try await begin()
            try await play()
        }

        /// A cue is handed over just as the call comes.
        @Test(.timeLimit(.minutes(2))) func cuesAndCallsThatMeet() async throws {
            for delay in 0..<12 {
                try await answerACheck()
                try await begin()
                let cue = OwnThread.begin { [night, first] in
                    (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
                }
                try await Task.sleep(for: .microseconds(delay * 700))
                hardware.send(.interruptionBegan)
                try await expectSilence()
                _ = await cue.value
                try await expectSilence()
                await night.endNight()
            }
        }

        @Test(.timeLimit(.minutes(2))) func cuesAndStopsThatMeet() async throws {
            try await answerACheck()
            try await begin()
            for delay in 0..<30 {
                let cue = OwnThread.begin { [night, first] in
                    (try? await night.play(signature: first, level: DBFS(value: -40))) != nil
                }
                try await Task.sleep(for: .microseconds(delay * 300))
                await night.stopCues()
                // One that was called only after the stop may sound.
                if await !cue.value { try await expectSilence() }
                await night.stopCues()
                try await expectSilence()
            }
        }

        // MARK: End

        @Test func theEndIsQuickAndComplete() async throws {
            await night.endNight()
            await night.stopCues()
            try await answerACheck()
            try await begin(noise: -40)
            try await play()
            hardware.hang(in: .halt)
            let start = ContinuousClock.now
            await night.endNight()
            #expect(.now - start < .seconds(1.5))
            try await expectSilence()
            hardware.goOn()
            try await untilOff()
            await #expect(throws: NightAudioError.notRunning) { try await play() }
            await night.endNight()
            #expect(hardware.mainThreadCalls == 0)
        }

        @Test func theEndAlsoEndsABegin() async throws {
            try await answerACheck()
            hardware.forgetSounds()
            hardware.hang(in: .activate)
            let begin = OwnThread.begin { [night] in
                (try? await night.beginNight(
                    source: .earbuds, noiseLevel: DBFS(value: -40), ceiling: DBFS(value: -40)))
                    != nil
            }
            try await until { hardware.isHanging }
            await night.endNight()
            hardware.goOn()
            #expect(await !begin.value)
            try await untilOff()
            #expect(!hardware.hasSounded)
        }

        @Test func nothingElsePlaysDuringANight() async throws {
            try await answerACheck()
            try await begin()
            hardware.forgetSounds()
            await #expect(throws: (any Error).self) {
                try await study.start(signature: first, mode: .overMusic)
            }
            await #expect(throws: (any Error).self) {
                try await check.begin(signature: first, source: .earbuds)
            }
            #expect(!hardware.hasSounded)
            try await play()
            await night.endNight()
            try await study.start(signature: first, mode: .overMusic)
            #expect(await study.isPlaying)
        }
    }
}
