import AVFoundation
import Testing

@testable import S2NightAudio

/// The tones of a night and the watch over the volume and Mono Audio, on a fake phone.
@MainActor
struct NightToneTests {
    let night = Night()
    var phone: FakeHardware { night.hardware }
    var controller: NightController { night.controller }

    /// Seconds from the start of a test until 01:00.
    private let wait = 3.0 * 3600

    /// Lets time pass until `seconds` after the start of the test.
    private func run(until seconds: Double) {
        night.run(seconds: Int(seconds - night.clock.uptime))
    }

    // MARK: Level

    @Test func nightToneNeverPassesTheCheck() async throws {
        for (output, check, expected) in [
            (FakeHardware.speaker, -50.0, -50.0), (FakeHardware.earbuds, -50, -56),
            (FakeHardware.speaker, -20, -20), (FakeHardware.earbuds, -158, -160),
        ] {
            phone.outputs = [output]
            phone.toneLevel = check
            await night.begin()
            let level = try #require(phone.nightToneLevels.last)
            #expect(level.dBFS == expected)
            controller.end()

            // Rendered, with all channels added up.
            let player = try SoundPlayer.night(
                try #require(NoiseLevel(-160)), tone: level,
                engine: try offlineEngine(sampleRate: 48_000, channels: 2))
            try player.start()
            // The peaks of the noise alone. A tone below them can't be told from them.
            let noise = levels(try renderSum(player, frames: 96_000), rate: 48_000).max() ?? 0
            #expect(noise < -140)
            #expect((player.renderer as? NightRenderer)?.playTone() == true)
            let loudest = levels(try renderSum(player, frames: 96_000), rate: 48_000).max() ?? 0
            #expect(loudest <= max(expected + 0.001, noise + 6))
            if expected > -100 { #expect(loudest > expected - 0.01) }

            // Whatever is asked for. Only a lower level is accepted.
            for asked in [0.0, 20, 1_000, check, -10] {
                let level = try #require(
                    NightToneLevel(check: check, outputs: [output], asked: asked))
                #expect(level.dBFS <= max(expected, -160))
            }
            #expect(NightToneLevel(check: check, outputs: [output], asked: -159)?.dBFS ?? 0 <= -159)
        }
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(NightToneLevel(check: bad, outputs: [FakeHardware.speaker]) == nil)
            #expect(NightToneLevel(check: -50, outputs: [FakeHardware.speaker], asked: bad) == nil)
        }
        // A speaker together with anything else, or nothing at all, doesn't count as the speaker.
        for outputs in [[FakeHardware.speaker, FakeHardware.earbuds], []] {
            #expect(NightToneLevel(check: -50, outputs: Set(outputs))?.dBFS == -56)
        }
    }

    // MARK: Time

    private func date(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    @Test func toneTimeIsTheNextOne() async throws {
        var toronto = Calendar(identifier: .gregorian)
        toronto.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
        let cases: [(now: String, hour: Int, minute: Int, next: String?)] = [
            ("2026-12-24T03:10:20Z", 1, 0, "2026-12-24T06:00:00Z"),  // 22:10 to 01:00
            ("2026-12-24T05:30:00Z", 1, 0, "2026-12-24T06:00:00Z"),  // 00:30 to 01:00
            ("2026-12-24T06:30:00Z", 1, 0, nil),  // 01:30: only tomorrow
            // The clocks go forward on 8 March 2026 at 02:00. It is 23:00 the evening before.
            ("2026-03-08T04:00:00Z", 1, 0, "2026-03-08T06:00:00Z"),
            ("2026-03-08T04:00:00Z", 2, 30, nil),  // never shown that night
            ("2026-03-08T04:00:00Z", 3, 0, "2026-03-08T07:00:00Z"),
            // They go back on 1 November 2026 at 02:00. It is 23:00 the evening before.
            ("2026-11-01T03:00:00Z", 1, 0, "2026-11-01T05:00:00Z"),
            ("2026-11-01T03:00:00Z", 3, 0, "2026-11-01T08:00:00Z"),
            ("2026-11-01T05:45:00Z", 1, 30, "2026-11-01T06:30:00Z"),  // 01:45, and 01:30 again
        ]
        for (now, hour, minute, next) in cases {
            let result = ToneTime(hour: hour, minute: minute)
                .next(after: try date(now), calendar: toronto)
            #expect(result == (try next.map { try date($0) }), "\(hour):\(minute) after \(now)")
        }

        // The default is 01:00, and moving the clock on the wall during the night changes nothing.
        await night.begin()
        night.clock.moveWallClock(-7_200)
        run(until: wait - 1)
        #expect(phone.nightTones.isEmpty)
        night.clock.moveWallClock(12_000)
        run(until: wait + 5)
        #expect(phone.nightTones == [wait])
    }

    @Test func badToneTimesStartNothing() async {
        // It is 22:00:00. Too soon, too late, and times that no clock shows.
        for (hour, minute, isFine) in [
            (22, 0, false), (22, 1, true), (9, 0, true), (9, 1, false), (21, 59, false),
            (24, 0, false), (1, 60, false), (-1, 0, false),
        ] {
            await night.check()
            let starts = phone.noiseStarts.count
            await controller.start(
                noiseLevel: -40, toneTime: ToneTime(hour: hour, minute: minute))
            #expect(controller.isRunning == isFine, "\(hour):\(minute)")
            #expect((phone.noiseStarts.count > starts) == isFine)
            if !isFine {
                #expect(controller.message?.contains("time of the tones") == true)
                #expect(phone.sessionActivations == 0)
                #expect(phone.recordingAttempts.isEmpty)
                #expect(controller.file == nil)
            }
            controller.end()
        }
        // 30 s ahead is too soon.
        night.clock.advance(30)
        await night.check()
        await controller.start(noiseLevel: -40, toneTime: ToneTime(hour: 22, minute: 1))
        #expect(!controller.isRunning)
    }

    // MARK: Tones

    @Test func nightTonesAreShortAndSpaced() async throws {
        // Rendered: the first 25 s, with a tone asked for once more while one sounds.
        let player = try offlinePlayer(
            try #require(NoiseLevel(-160)), tone: -50, sampleRate: 48_000)
        await night.check()
        phone.player = player
        await controller.start(noiseLevel: -160)
        run(until: wait - 1)
        var sound: [Float] = []
        for second in 0..<25 {
            night.run(seconds: 1)
            sound += try renderSum(player, frames: 24_000)
            if second == 1 { _ = (player.renderer as? NightRenderer)?.playTone() }
            sound += try renderSum(player, frames: 24_000)
        }
        let audible = levels(sound, rate: 48_000).map { $0 > -120 }
        let starts = audible.indices.filter { audible[$0] && ($0 == 0 || !audible[$0 - 1]) }
        #expect(starts.count == 3)
        #expect(zip(starts, starts.dropFirst()).allSatisfy { abs($1 - $0 - 1_000) <= 3 })
        for start in starts {
            let length = audible[start...].prefix { $0 }.count
            #expect(length <= 200)
            #expect(length >= 197)
        }
        // It fades in and out: the first and last 10 ms are far below the level.
        for start in starts {
            let shape = levels(sound, rate: 48_000)[start..<(start + 197)]
            #expect((shape.first ?? 0) < -60)
            #expect((shape.max() ?? 0) <= -49.99)
        }

        // The whole night: 60 tones, 10 s apart, none more than 10 minutes after the first was due.
        run(until: 11 * 3600)
        #expect(phone.nightTones == (0..<60).map { wait + Double($0) * 10 })
        #expect(controller.tonesPlayed == 60)
    }

    @Test func lateTonesAreLeftOut() async {
        await night.begin()
        // The app gets no time until 25 s after the first one was due: three are left out.
        night.clock.advance(wait + 25)
        phone.deliverLevel()
        controller.playDueTone()
        #expect(phone.nightTones.isEmpty)
        // Half a second late is fine, more than one second isn't.
        for (due, late, plays) in [(30.0, 0.5, true), (40, 1.25, false), (50, 1, true)] {
            night.clock.advance(wait + due + late - night.clock.uptime)
            let count = phone.nightTones.count
            phone.deliverLevel()
            controller.playDueTone()
            #expect(phone.nightTones.count == count + (plays ? 1 : 0))
            // Asking again brings nothing.
            controller.playDueTone()
            #expect(phone.nightTones.count == count + (plays ? 1 : 0))
        }
        // After ten minutes without time, all of them are over.
        let count = phone.nightTones.count
        night.clock.advance(wait + 601 - night.clock.uptime)
        night.run(seconds: 3600)
        #expect(phone.nightTones.count == count)
        #expect(night.text(controller.file).contains("tone left-out cause=late"))
    }

    @Test func noToneWithoutLevels() async {
        await night.begin()
        run(until: wait)
        #expect(phone.nightTones == [wait])
        // The microphone delivers nothing for 25 s: two tones are left out, and the noise stays on.
        for _ in 0..<25 {
            night.clock.advance(1)
            controller.tick()
        }
        #expect(phone.nightTones == [wait])
        #expect(phone.isNoisePlaying)
        // It is back, and so are the tones, without making up for any.
        run(until: wait + 45)
        #expect(phone.nightTones == [wait, wait + 30, wait + 40])
        #expect(night.text(controller.file).contains("tone left-out cause=no-levels"))
        // Too short a gap to count as a loss, but the last level is 2 s old when the next tone is due.
        run(until: wait + 48)
        night.clock.advance(2)
        controller.playDueTone()
        #expect(controller.isRecording)
        #expect(phone.nightTones == [wait, wait + 30, wait + 40])
    }

    // MARK: The watch

    /// After a stop during the tones: silence at once, and nothing later in the night.
    private func expectSilenceForTheNight(cause: String) {
        #expect(controller.noise == .silenced(cause: cause))
        #expect(!phone.isNoisePlaying)
        let count = phone.nightTones.count
        night.run(seconds: 1200)
        #expect(phone.nightTones.count == count)
        #expect(!phone.isNoisePlaying)
        #expect(controller.isRecording)
        #expect(phone.noiseStarts.count == 1)
    }

    @Test(arguments: [true, false]) func louderVolumeSilencesForTheNight(byEvent: Bool)
        async throws
    {
        // The night starts quieter than the check. Up to the check's volume all is fine.
        await night.check()
        let player = try offlinePlayer(try #require(NoiseLevel(-40)), sampleRate: 48_000)
        phone.player = player
        phone.outputVolume = 0.25
        await controller.start(noiseLevel: -40)
        run(until: wait + 12)
        phone.outputVolume = 0.5
        phone.onChange?(.volume(0.5))
        night.run(seconds: 5)
        #expect(controller.noise == .playing)
        #expect(phone.nightTones.count == 2)
        #expect(try render(player, frames: 4_800).contains { $0 != 0 })

        phone.outputVolume = 0.5625
        if byEvent { phone.onChange?(.volume(0.5625)) } else { controller.tick() }
        let after = try render(player, frames: 48_000)
        #expect(after.dropFirst(2_400).allSatisfy { $0 == 0 })
        phone.outputVolume = 0.25  // back again
        phone.onChange?(.volume(0.25))
        expectSilenceForTheNight(cause: "volume-above-check")
    }

    @Test func quieterVolumeStopsNothing() async {
        await night.begin()
        run(until: wait + 5)
        for volume in [Float(0.4), 0, 0.5] {
            phone.outputVolume = volume
            phone.onChange?(.volume(volume))
            night.run(seconds: 5)
            #expect(controller.noise == .playing)
        }
        run(until: wait + 1000)
        #expect(phone.nightTones.count == 60)
    }

    @Test(arguments: [true, false]) func monoAudioChangeSilences(byEvent: Bool) async {
        func change(to isOn: Bool) {
            phone.isMonoAudio = isOn
            if byEvent { phone.onChange?(.monoAudio(isOn)) } else { controller.tick() }
        }
        // A check, in both directions.
        for isOn in [true, false] {
            await controller.startCheck()
            controller.tick()
            #expect(controller.isChecking)
            change(to: isOn)
            #expect(!controller.isChecking)
            #expect(!phone.isToneSounding)
            controller.heard()
            #expect(controller.checkResult == nil)
        }
        // The start of a night.
        await night.check()
        phone.isMonoAudio = true
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning)
        #expect(phone.noiseStarts.isEmpty)
        #expect(!phone.isSessionActive)
        #expect(controller.message?.contains("new hearing check") == true)
        // A night, during the tones.
        phone.isMonoAudio = false
        await night.begin()
        run(until: wait + 5)
        #expect(controller.noise == .playing)
        change(to: true)
        change(to: false)
        expectSilenceForTheNight(cause: "mono-audio-change")
    }

    /// An event that came where the setting can't be read stops the night too.
    @Test func anUnreadMonoAudioChangeSilences() async {
        await night.begin()
        phone.onChange?(.monoAudio(nil))
        expectSilenceForTheNight(cause: "mono-audio-change")
    }

    // MARK: The file

    @Test func fileHoldsTonesVolumeAndRoutes() async throws {
        await night.begin()
        run(until: wait + 1)
        let start = night.clock.now.timeIntervalSince1970 - 1
        phone.outputVolume = 0.4
        phone.onChange?(.volume(0.4))
        night.run(seconds: 1)
        phone.outputVolume = 0.3
        night.run(seconds: 1)
        phone.isOtherAudioPlaying = true
        night.run(seconds: 2)
        phone.isOtherAudioPlaying = false
        night.run(seconds: 1)
        phone.onChange?(
            .route(
                [FakeHardware.speaker], reason: "old-device-gone", before: ["BluetoothA2DPOutput"]))
        let file = try #require(controller.file)
        let text = night.text(file)
        for line in [
            "E,\(start),tone level=-56.0\n", "volume now=0.40 by=event\n",
            "volume now=0.30 by=asking\n", "other-audio on\n", "other-audio off\n",
            "route reason=old-device-gone before=BluetoothA2DPOutput after=Speaker\n",
        ] {
            #expect(text.components(separatedBy: line).count == 2, "\(line)")
        }
        for output in [FakeHardware.speaker, FakeHardware.earbuds] {
            #expect(!text.contains(output.uid))
        }
    }
}
