import AVFoundation
import Testing

@testable import S2NightAudio

/// The tone, on rendered audio.
@MainActor
struct ToneTests {
    @Test(arguments: [44_100.0, 48_000]) func checkStartsSilentAndRisesSlowly(rate: Double) throws {
        let tone = try offlineTone(sampleRate: rate)
        let levels = levels(try renderSum(tone, frames: Int(rate) * 20), rate: rate)
        #expect(levels.count == 2_000)
        #expect((levels.first ?? 0) <= -80)
        let reached = try #require(levels.firstIndex { $0 >= -80.01 })
        #expect(reached <= 100)
        // From -80 on: no jump, never faster than 5 dB in a second, and 3 dB in a second on average.
        let rise = Array(levels[reached...])
        #expect(zip(rise, rise.dropFirst()).allSatisfy { abs($1 - $0) <= 0.5 })
        #expect(zip(rise, rise.dropFirst(100)).allSatisfy { $1 - $0 <= 5 })
        let seconds = Double(rise.count - 1) / 100
        #expect(abs(((rise.last ?? 0) + 80) / seconds - 3) < 0.05)
    }

    @Test(arguments: [44_100.0, 48_000]) func checkNeverPassesItsLimit(rate: Double) throws {
        let tone = try offlineTone(sampleRate: rate)
        let samples = try renderSum(tone, frames: Int(rate) * 35)
        #expect(samples.allSatisfy { abs($0) <= 0.100001 })  // -20 dBFS
        let levels = levels(samples, rate: rate)
        #expect((levels.max() ?? -160) > -20.1)  // it gets there
    }

    @Test(arguments: [44_100.0, 48_000]) func unansweredCheckEndsWithoutAResult(rate: Double)
        async throws
    {
        let night = Night()
        let tone = try offlineTone(sampleRate: rate)
        night.hardware.player = tone
        await night.controller.startCheck()
        // Nothing but the audio runs: the main thread can't be what ends it.
        let levels = levels(try renderSum(tone, frames: Int(rate) * 40), rate: rate)
        let top = try #require(levels.firstIndex { $0 > -20.01 })
        let end = try #require(levels.lastIndex { $0 > -160 })
        #expect(end - top <= 1_000)
        #expect(end - top > 100)

        night.controller.tick()
        #expect(!night.controller.isChecking)
        #expect(night.controller.checkResult == nil)
        #expect(night.controller.message != nil)
        #expect(!night.hardware.isSessionActive)
        #expect(!night.hardware.isRecordingEngineRunning)
    }

    /// iOS may put all channels into one. A tone's level means their sum, in the check and at night.
    @Test(arguments: [44_100.0, 48_000], [1, 2])
    func foldedToneStaysUnderTheLimit(rate: Double, channels: Int) throws {
        let count = AVAudioChannelCount(channels)
        let check = levels(
            try renderSum(
                try offlineTone(sampleRate: rate, channels: count), frames: Int(rate) * 25),
            rate: rate)
        #expect((check.max() ?? 0) <= -19.999)
        #expect((check.max() ?? 0) > -20.01)

        let player = try offlinePlayer(
            try #require(NoiseLevel(-160)), tone: -20, sampleRate: rate, channels: count)
        #expect((player.renderer as? NightRenderer)?.playTone() == true)
        let tone = levels(try renderSum(player, frames: Int(rate) * 3), rate: rate)
        #expect((tone.max() ?? 0) <= -19.999)
        #expect((tone.max() ?? 0) > -20.01)
    }

    /// At several moments of the rise, the answer is what the rendered audio measures just then.
    @Test(arguments: [0.5, 1.234, 7.77, 15, 19.9, 24]) func heardReturnsTheSoundingLevel(
        seconds: Double
    ) async throws {
        let night = Night()
        let tone = try offlineTone()
        night.hardware.player = tone
        await night.controller.startCheck()
        let sounding = levels(try renderSum(tone, frames: Int(seconds * 48_000)), rate: 48_000)
        night.controller.heard()
        let result = try #require(night.controller.checkResult)
        #expect(abs(result.level - (sounding.last ?? 0)) < 0.1)
        #expect(result.level.isFinite && (-160...0).contains(result.level))

        let after = try render(tone, frames: 48_000)
        #expect(after.dropFirst(2_400).allSatisfy { $0 == 0 })
        #expect(!night.controller.isChecking)
    }

    /// What was rendered but can't have been heard yet doesn't count.
    @Test func theWayToTheEarCounts() throws {
        for delay in [0.0, 0.05, 0.25] {
            let tone = try offlineTone()
            let levels = levels(try renderSum(tone, frames: 480_000), rate: 48_000)
            let heard = try #require((tone.renderer as? ToneRenderer)?.heard(delay: delay))
            #expect(abs(heard - levels[levels.count - 1 - Int(delay * 100)]) < 0.1)
        }
        // A tap before anything was rendered, or before it can have arrived, gives digital silence.
        let early = try offlineTone()
        #expect((early.renderer as? ToneRenderer)?.heard(delay: 0) == -160)
        let late = try offlineTone()
        _ = try render(late, frames: 480)
        #expect((late.renderer as? ToneRenderer)?.heard(delay: 1) == -160)
    }
}

/// The check and the night after it, on a fake phone.
@MainActor
struct CheckTests {
    let night = Night()
    var phone: FakeHardware { night.hardware }
    var controller: NightController { night.controller }

    @Test func checkHasTheSetUpOfTheNight() async {
        await controller.startCheck()
        #expect(controller.isChecking)
        #expect(phone.isSessionActive)
        #expect(phone.isRecordingEngineRunning)
        #expect(phone.toneStarts == 1)
        #expect(phone.noiseStarts.isEmpty)
        night.run(seconds: 3)
        #expect(controller.isChecking)
        #expect(controller.file == nil)
        #expect(!night.filesExist)
        controller.heard()
        #expect(!phone.isSessionActive)
        #expect(!phone.isRecordingEngineRunning)
    }

    @Test func checkNeedsTheForeground() async {
        phone.isInForeground = false
        await controller.startCheck()
        #expect(!controller.isChecking)
        #expect(phone.sessionActivations == 0)
        #expect(phone.toneStarts == 0)
    }

    @Test func aFailedCheckLeavesNothingRunning() async {
        for _ in 0..<2 {
            phone.activationFails.toggle()
            phone.recordingFails = !phone.activationFails
            await controller.startCheck()
            #expect(!controller.isChecking)
            #expect(controller.message != nil)
            #expect(phone.toneStarts == 0)
            #expect(!phone.isSessionActive)
            #expect(!phone.isRecordingEngineRunning)
        }
    }

    @Test func aLateOrSecondTapGivesNothing() async {
        // A second tap changes nothing.
        await controller.startCheck()
        controller.heard()
        let result = controller.checkResult
        #expect(result?.level == -50)
        phone.toneLevel = -30
        controller.heard()
        #expect(controller.checkResult == result)

        // After the end, before and after a tick has noticed it.
        for ticks in [false, true] {
            await controller.startCheck()
            phone.endTone()
            if ticks { controller.tick() }
            controller.heard()
            #expect(!controller.isChecking)
            #expect(controller.checkResult == nil)
        }

        await controller.startCheck()
        controller.cancelCheck()
        #expect(!controller.isChecking)
        #expect(!phone.isToneSounding)
        controller.heard()
        #expect(controller.checkResult == nil)
    }

    @Test func aNewCheckDropsTheOldResult() async {
        await controller.startCheck()
        controller.heard()
        #expect(controller.checkResult != nil)
        await controller.startCheck()
        #expect(controller.checkResult == nil)
        controller.cancelCheck()
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning)

        // Also if the new one can't start.
        await controller.startCheck()
        controller.heard()
        phone.isOtherAudioPlaying = true
        await controller.startCheck()
        #expect(!controller.isChecking)
        #expect(controller.checkResult == nil)

        // A check in place of a running one starts from the beginning.
        phone.isOtherAudioPlaying = false
        await controller.startCheck()
        let starts = phone.toneStarts
        await controller.startCheck()
        #expect(phone.toneStarts == starts + 1)
        #expect(controller.isChecking)
        #expect(controller.checkResult == nil)
    }

    enum Cause: CaseIterable {
        case outputs, interruption, engine, mediaReset, volumeReport, volumeWithoutReport,
            otherAudio,
            leftForeground
    }

    @Test(arguments: Cause.allCases) func checkIsCancelledByEachChange(cause: Cause) async throws {
        let tone = try offlineTone()
        phone.player = tone
        await controller.startCheck()
        let before = try render(tone, frames: 48_000)
        #expect(before.suffix(100).contains { $0 != 0 })
        // Nothing has changed yet.
        phone.notifyRoute()
        phone.onChange?(.volume(phone.outputVolume))
        phone.onChange?(.interruptionEnded)
        controller.tick()
        #expect(controller.isChecking)

        switch cause {
        case .outputs:
            phone.outputs = [FakeHardware.speaker]
            phone.notifyRoute()
        case .interruption: phone.onChange?(.interruptionBegan)
        case .engine: phone.onChange?(.engineConfiguration)
        case .mediaReset: phone.onChange?(.mediaServicesReset)
        case .volumeReport: phone.onChange?(.volume(0.4))
        case .volumeWithoutReport:
            phone.outputVolume = 0.4
            controller.tick()
        case .otherAudio:
            phone.isOtherAudioPlaying = true
            controller.tick()
        case .leftForeground: phone.onChange?(.leftForeground)
        }
        let after = try render(tone, frames: 48_000)
        #expect(after.dropFirst(2_400).allSatisfy { $0 == 0 })
        #expect(!controller.isChecking)
        #expect(!phone.isSessionActive)
        #expect(controller.message?.contains("cancelled") == true)
        controller.heard()
        #expect(controller.checkResult == nil)
        // It doesn't start again by itself.
        phone.onChange?(.interruptionEnded)
        night.run(seconds: 60)
        #expect(!controller.isChecking)
        #expect(phone.toneStarts == 1)
    }

    /// A change that nobody reported before the tap.
    @Test func aTapAfterAnUnseenChangeGivesNothing() async {
        for change in 0..<3 {
            phone.outputs = [FakeHardware.earbuds]
            phone.outputVolume = 0.5
            phone.isOtherAudioPlaying = false
            await controller.startCheck()
            switch change {
            case 0: phone.outputs = [FakeHardware.speaker]
            case 1: phone.outputVolume = 0.6
            default: phone.isOtherAudioPlaying = true
            }
            controller.heard()
            #expect(controller.checkResult == nil)
            #expect(!phone.isToneSounding)
        }
    }

    @Test func checkWaitsForOtherAudio() async {
        phone.isOtherAudioPlaying = true
        await controller.startCheck()
        #expect(!controller.isChecking)
        #expect(controller.message != nil)
        #expect(phone.sessionActivations == 0)
        #expect(phone.toneStarts == 0)
        // It doesn't start by itself when the other app stops.
        phone.isOtherAudioPlaying = false
        night.run(seconds: 10)
        #expect(phone.toneStarts == 0)
        await controller.startCheck()
        #expect(controller.isChecking)
    }

    private func expectNoNight() async {
        let starts = phone.noiseStarts.count
        phone.recordingAttempts = []
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning)
        #expect(controller.message?.contains("new hearing check") == true)
        #expect(phone.noiseStarts.count == starts)
        #expect(phone.recordingAttempts.isEmpty)
        #expect(!phone.isSessionActive)
        #expect(controller.file == nil)
    }

    @Test func nightNeedsAFreshCheck() async {
        // None.
        await expectNoNight()
        // Too old by a second, and just young enough.
        await night.check()
        night.clock.advance(3_601)
        await expectNoNight()
        await night.check()
        night.clock.advance(3_600)
        await controller.start(noiseLevel: -40)
        #expect(controller.isRunning)
        // Used twice.
        controller.end()
        await expectNoNight()
        // Other outputs.
        await night.check()
        phone.outputs = [FakeHardware.speaker]
        await expectNoNight()
        // A louder volume. A lower one is fine.
        phone.outputs = [FakeHardware.earbuds]
        await night.check()
        phone.outputVolume = 0.51
        await expectNoNight()
        phone.outputVolume = 0.5
        await night.check()
        phone.outputVolume = 0.3  // also during the night
        await controller.start(noiseLevel: -40)
        #expect(controller.isRunning)
    }

    @Test func noCheckDuringANight() async {
        await night.start()
        await controller.startCheck()
        #expect(!controller.isChecking)
        #expect(phone.toneStarts == 1)  // the one before the night
        #expect(phone.isNoisePlaying)
        #expect(controller.isRunning)

        // And no night during a check.
        controller.end()
        await controller.startCheck()
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning)
        #expect(controller.isChecking)
        #expect(phone.noiseStarts.count == 1)
    }
}
