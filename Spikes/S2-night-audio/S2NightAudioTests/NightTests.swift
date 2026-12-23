import AVFoundation
import Testing

@testable import S2NightAudio

@MainActor
struct NightTests {
    let night = Night()
    var phone: FakeHardware { night.hardware }
    var controller: NightController { night.controller }

    // MARK: Start

    @Test func startWithoutPermissionStartsNothing() async {
        for (before, after) in [
            (MicrophonePermission.denied, MicrophonePermission.denied),
            (.notAsked, .denied), (.notAsked, .granted),
        ] {
            phone.microphonePermission = before
            phone.permissionAfterAsking = after
            await night.start()
            #expect(!controller.isRunning)
            #expect(controller.message != nil)
            #expect(phone.sessionActivations == 0)
            #expect(phone.recordingAttempts.isEmpty)
            #expect(phone.noiseStarts.isEmpty)
            #expect(controller.file == nil)
            #expect(!night.filesExist)
        }
        // The same tap does start a night once the permission is there.
        await night.start()
        #expect(controller.isRunning)
    }

    @Test func launchStartsNothing() async {
        let changes: [AudioChange] = [
            .route, .interruptionBegan, .interruptionEnded, .engineConfiguration,
            .mediaServicesReset,
        ]
        for change in changes { phone.onChange?(change) }
        night.run(seconds: 60)
        #expect(!controller.isRunning)
        #expect(phone.sessionActivations == 0)
        #expect(phone.recordingAttempts.isEmpty)
        #expect(phone.noiseStarts.isEmpty)
        #expect(!night.filesExist)
        // The app that hosts these tests was opened too.
        #expect(!S2NightAudioApp.controller.isRunning)
        #expect(S2NightAudioApp.controller.file == nil)
    }

    @Test func startInTheBackgroundStartsNothing() async {
        phone.isInForeground = false
        await night.start()
        #expect(!controller.isRunning)
        #expect(phone.sessionActivations == 0)
    }

    @Test func aFailedStartLeavesNothingRunning() async {
        phone.recordingFails = true
        await night.start()
        #expect(!controller.isRunning)
        #expect(controller.message != nil)
        #expect(phone.noiseStarts.isEmpty)
        #expect(!phone.isSessionActive)
        #expect(!night.filesExist)
    }

    // MARK: Noise level

    @Test func noiseLevelIsLimited() async {
        for (asked, used) in [(0.0, -30.0), (-29.9, -30), (-30, -30), (-45, -45), (-500, -160)] {
            await night.start(asked)
            #expect(phone.noiseStarts.last?.dBFS == used)
            controller.end()
        }
    }

    @Test func badNoiseLevelsAreRefused() async {
        for level in [Double.nan, .infinity, -.infinity, 0.1, 20] {
            await night.start(level)
            #expect(!controller.isRunning)
            #expect(phone.sessionActivations == 0)
            #expect(phone.recordingAttempts.isEmpty)
            #expect(phone.noiseStarts.isEmpty)
        }
    }

    // MARK: Silence for the night

    /// Checks that `change` silences the noise at once, that nothing brings it back, that the recording
    /// goes on, and that a tap for a new night does bring it back.
    private func expectSilenceForTheNight(after change: AudioChange, cause: String) async {
        await night.start()
        #expect(phone.isNoisePlaying)
        phone.onChange?(change)
        #expect(!phone.isNoisePlaying)
        #expect(controller.noise == .silenced(cause: cause))

        night.run(seconds: 60)
        #expect(controller.isRecording)
        for later in [
            AudioChange.interruptionEnded, .route, .mediaServicesReset, .interruptionBegan,
        ] {
            phone.onChange?(later)
            night.run(seconds: 60)
            #expect(!phone.isNoisePlaying)
            #expect(controller.isRecording)
        }
        phone.outputs = [FakeHardware.earbuds]  // the first output is back
        phone.onChange?(.route)
        await controller.start(noiseLevel: -40)  // no new night while this one runs
        night.run(seconds: 3600)
        #expect(!phone.isNoisePlaying)
        #expect(phone.noiseStarts.count == 1)

        controller.end()
        await night.start()
        #expect(phone.isNoisePlaying)
        controller.end()
    }

    @Test func outputChangeSilencesForTheNight() async {
        phone.outputs = [FakeHardware.earbuds]
        await night.start()
        // The same type with another UID is another output.
        phone.outputs = [Output(type: FakeHardware.earbuds.type, uid: "another")]
        phone.onChange?(.route)
        #expect(!phone.isNoisePlaying)
        controller.end()

        phone.outputs = [FakeHardware.earbuds]
        await night.start()
        phone.noiseStarts = []
        phone.outputs = [FakeHardware.speaker]
        phone.onChange?(.route)
        #expect(controller.noise == .silenced(cause: "output-change"))
        phone.outputs = [FakeHardware.earbuds]
        phone.onChange?(.route)
        phone.onChange?(.interruptionEnded)
        night.run(seconds: 3600)
        #expect(!phone.isNoisePlaying)
        #expect(phone.noiseStarts.isEmpty)
        #expect(controller.isRecording)
        controller.end()
        await night.start()
        #expect(phone.isNoisePlaying)
    }

    @Test func interruptionSilencesForTheNight() async {
        await expectSilenceForTheNight(after: .interruptionBegan, cause: "interruption")
    }

    @Test func engineConfigurationChangeSilencesForTheNight() async {
        await expectSilenceForTheNight(after: .engineConfiguration, cause: "engine-configuration")
    }

    @Test func mediaResetSilencesForTheNight() async {
        await expectSilenceForTheNight(after: .mediaServicesReset, cause: "media-reset")
    }

    @Test func sameOutputNotificationChangesNothing() async {
        await night.start()
        let before = night.text(controller.file)
        for _ in 0..<5 { phone.onChange?(.route) }
        #expect(phone.isNoisePlaying)
        #expect(controller.noise == .playing)
        #expect(controller.isRecording)
        #expect(phone.recordingAttempts.count == 1)
        #expect(phone.sessionActivations == 1)
        #expect(night.text(controller.file) == before)
    }

    // MARK: Recording

    @Test func recordingRetriesWithoutNoise() async {
        await night.start()
        phone.recordingFails = true
        phone.onChange?(.interruptionBegan)
        #expect(!controller.isRecording)
        phone.recordingAttempts = [night.clock.uptime]
        night.run(seconds: 2 * 3600)
        let attempts = phone.recordingAttempts + [night.clock.uptime]
        #expect(zip(attempts, attempts.dropFirst()).allSatisfy { $1 - $0 <= 30 })
        #expect(!controller.isRecording)

        // The end of the interruption is tried at once.
        let count = phone.recordingAttempts.count
        phone.recordingFails = false
        phone.onChange?(.interruptionEnded)
        #expect(phone.recordingAttempts.count == count + 1)
        night.run(seconds: 1)
        #expect(controller.isRecording)
        #expect(phone.noiseStarts.count == 1)
        #expect(!phone.isNoisePlaying)

        let text = night.text(controller.file)
        #expect(text.contains("recording off"))
        #expect(text.components(separatedBy: "recording on").count == 3)
    }

    /// A microphone that claims to run but delivers nothing is started again too.
    @Test func aSilentRecordingIsRestarted() async {
        await night.start()
        for _ in 0..<30 {
            night.clock.advance(1)
            controller.tick()
        }
        #expect(!controller.isRecording)
        #expect(phone.recordingAttempts.count >= 4)
        #expect(phone.isNoisePlaying)
        night.run(seconds: 2)
        #expect(controller.isRecording)
        #expect(phone.noiseStarts.count == 1)
    }

    /// iOS gives only a little time, so each loss and each failed attempt must ask again.
    @Test func everyAttemptAsksToStayAwake() async {
        // Before the first levels.
        await controller.start(noiseLevel: -40)
        #expect(!phone.isKeptAwake)
        phone.recordingFails = true
        phone.onChange?(.interruptionBegan)
        #expect(phone.isKeptAwake)

        // The time runs out, the app sleeps through a long call, and the attempt at its end fails.
        phone.isKeptAwake = false
        night.clock.advance(1800)
        phone.onChange?(.interruptionEnded)
        #expect(!controller.isRecording)
        #expect(phone.isKeptAwake)

        // The same for an attempt that fails later.
        phone.isKeptAwake = false
        night.run(seconds: 5)
        #expect(phone.isKeptAwake)

        // Once levels arrive, no more time is needed.
        phone.recordingFails = false
        night.run(seconds: 6)
        #expect(controller.isRecording)
        #expect(!phone.isKeptAwake)
    }

    /// A microphone that needs a few seconds is noticed without another start.
    @Test func aSlowMicrophoneIsNoticed() async {
        await controller.start(noiseLevel: -40)
        for _ in 0..<4 {
            night.clock.advance(1)
            controller.tick()
        }
        #expect(!controller.isRecording)
        phone.deliverLevel()
        controller.tick()
        #expect(controller.isRecording)
        #expect(phone.recordingAttempts.count == 1)
    }

    // MARK: Files

    @Test func filesAreLeftOutOfBackups() async throws {
        await night.start()
        #expect(!night.text(controller.file).isEmpty)
        let folder = URL(filePath: night.folder.path)
        #expect(
            try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
                == true)
        #expect(controller.file?.url.deletingLastPathComponent().path == folder.path)
    }

    @Test func filesHoldNoIdentifiers() async throws {
        await night.start()
        let file = controller.file
        night.run(seconds: 20)
        phone.outputs = [FakeHardware.speaker]
        phone.onChange?(.route)
        phone.onChange?(.interruptionBegan)
        phone.onChange?(.interruptionEnded)
        phone.onChange?(.engineConfiguration)
        phone.onChange?(.mediaServicesReset)
        phone.power.isLowPowerMode = true
        night.run(seconds: 20)
        controller.end()
        let text = night.text(file)
        let name = try #require(file?.url.lastPathComponent)
        for output in [FakeHardware.speaker, FakeHardware.earbuds] {
            #expect(text.contains(output.type))
            #expect(!text.contains(output.uid))
            #expect(!name.contains(output.uid))
        }
        for event in [
            "start noise=-40.0 output=BluetoothA2DPOutput", "recording on input=MicrophoneBuiltIn",
            "noise off cause=output-change", "output now=Speaker", "interruption began",
            "interruption ended", "engine-configuration", "media-reset", "recording off",
            "power battery=80% charging=true low=true", "end cause=tap",
        ] { #expect(text.contains(event)) }
        // Nothing but the two kinds of lines, with letters, digits and a few signs.
        for line in text.split(separator: "\n") {
            #expect(line.wholeMatch(of: /L \d+\.\d -?\d+\.\d|E \d+\.\d [A-Za-z0-9 =+%.-]+/) != nil)
        }
    }

    @Test func aFailedWriteDoesNotDelayAStop() async throws {
        // A file where the folder's parent should be: nothing can be written.
        let parent = night.folder.deletingLastPathComponent()
        try Data().write(to: parent)
        await night.start()
        let file = try #require(controller.file)
        #expect(night.text(file).isEmpty)
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.writingFails)
        #expect(controller.isRunning)

        // A write that hangs.
        let release = DispatchSemaphore(value: 0)
        file.queue.async { release.wait() }
        // Lets go by itself, so that a stop that waits for the disk fails here instead of hanging.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { release.signal() }
        let took = ContinuousClock().measure { phone.onChange?(.interruptionBegan) }
        #expect(!phone.isNoisePlaying)
        #expect(took < .milliseconds(50))

        // Nothing is lost once the disk works again.
        file.queue.sync {}
        try FileManager.default.removeItem(at: parent)
        phone.onChange?(.interruptionEnded)
        let text = night.text(file)
        #expect(text.contains("start noise"))
        #expect(text.contains("noise off cause=interruption"))
        try await Task.sleep(for: .milliseconds(50))
        #expect(!controller.writingFails)
    }

    @Test func levelsReachTheFileWithoutAnEnd() async throws {
        let file = NightFile(folder: night.folder, start: .now) { _ in }
        file.add([Level(start: .now, dBFS: -50)])
        try await Task.sleep(for: .seconds(NightFile.flushInterval + 0.5))
        file.add([Level(start: .now, dBFS: -51)])
        #expect(night.text(file).contains("-50.0"))
    }

    // MARK: End

    @Test func nightEndsAfter12Hours() async {
        await night.start()
        let file = controller.file
        night.run(seconds: 12 * 3600 - 10)
        #expect(controller.isRunning)
        #expect(phone.isNoisePlaying)
        night.run(seconds: 10)
        #expect(!controller.isRunning)
        #expect(!phone.isNoisePlaying)
        #expect(!phone.isRecordingEngineRunning)
        #expect(!phone.isSessionActive)
        #expect(controller.file == nil)
        let text = night.text(file)
        #expect(text.hasSuffix("end cause=12-hours\n"))

        night.run(seconds: 3600)
        file?.add([Level(start: .now, dBFS: -50)])
        #expect(night.text(file) == text)
        #expect(phone.noiseStarts.count == 1)
    }
}
