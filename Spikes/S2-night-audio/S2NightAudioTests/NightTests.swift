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
            for tapsCheck in [true, false] {
                phone.microphonePermission = before
                phone.permissionAfterAsking = after
                if tapsCheck {
                    await controller.startCheck()
                } else {
                    await controller.start(noiseLevel: -40)
                }
                #expect(!controller.isRunning)
                #expect(!controller.isChecking)
                #expect(controller.message != nil)
                #expect(phone.sessionActivations == 0)
                #expect(phone.recordingAttempts.isEmpty)
                #expect(phone.toneStarts == 0)
                #expect(phone.noiseStarts.isEmpty)
                #expect(controller.file == nil)
                #expect(!night.filesExist)
            }
        }
        // The same taps do start a night once the permission is there.
        await night.start()
        #expect(controller.isRunning)
    }

    @Test func launchStartsNothing() async {
        let changes: [AudioChange] = [
            .route([FakeHardware.speaker]), .interruptionBegan, .interruptionEnded,
            .engineConfiguration, .mediaServicesReset, .volume(1), .monoAudio(true),
            .leftForeground,
        ]
        for change in changes { phone.onChange?(change) }
        night.run(seconds: 60)
        #expect(!controller.isRunning)
        #expect(!controller.isChecking)
        #expect(controller.checkResult == nil)
        #expect(phone.sessionActivations == 0)
        #expect(phone.recordingAttempts.isEmpty)
        #expect(phone.toneStarts == 0)
        #expect(phone.noiseStarts.isEmpty)
        #expect(!night.filesExist)
        // The app that hosts these tests was opened too.
        #expect(!S2NightAudioApp.controller.isRunning)
        #expect(S2NightAudioApp.controller.file == nil)
    }

    @Test func startInTheBackgroundStartsNothing() async {
        await night.check()
        phone.isInForeground = false
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning)
        #expect(phone.sessionActivations == 0)
    }

    @Test func aFailedStartLeavesNothingRunning() async {
        await night.check()
        phone.recordingFails = true
        await controller.start(noiseLevel: -40)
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
            AudioChange.interruptionEnded, .route([FakeHardware.speaker]), .mediaServicesReset,
            .interruptionBegan,
        ] {
            phone.onChange?(later)
            night.run(seconds: 60)
            #expect(!phone.isNoisePlaying)
            #expect(controller.isRecording)
        }
        phone.outputs = [FakeHardware.earbuds]  // the first output is back
        phone.notifyRoute()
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
        phone.notifyRoute()
        #expect(!phone.isNoisePlaying)
        controller.end()

        phone.outputs = [FakeHardware.earbuds]
        await night.start()
        phone.noiseStarts = []
        phone.outputs = [FakeHardware.speaker]
        phone.notifyRoute()
        #expect(controller.noise == .silenced(cause: "output-change"))
        phone.outputs = [FakeHardware.earbuds]
        phone.notifyRoute()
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

    /// Except for one line in the file. Levels that were still waiting may be written with it.
    @Test func sameOutputNotificationChangesNothing() async {
        await night.start()
        func events() -> [Substring] {
            night.text(controller.file).split(separator: "\n").filter { $0.hasPrefix("E,") }
        }
        let before = events()
        for _ in 0..<5 {
            phone.onChange?(
                .route(phone.outputs, reason: "category", before: ["BluetoothA2DPOutput"]))
        }
        #expect(phone.isNoisePlaying)
        #expect(controller.noise == .playing)
        #expect(controller.isRecording)
        #expect(phone.recordingAttempts.count == 1)
        #expect(phone.sessionActivations == 1)
        let line =
            "E,\(night.clock.now.timeIntervalSince1970),"
            + "route reason=category before=BluetoothA2DPOutput after=BluetoothA2DPOutput"
        #expect(
            events().map(String.init) == before.map(String.init) + Array(repeating: line, count: 5))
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
        await night.begin()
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

    /// Levels that arrived before a restart are no sign of it, also when the restart itself fails.
    @Test func oldLevelsDoNotCountAsARestart() async {
        await night.begin()
        phone.deliverLevel()  // arrived, but not noticed by a tick yet
        phone.activationFails = true
        phone.onChange?(.mediaServicesReset)
        controller.tick()
        #expect(!controller.isRecording)
        #expect(phone.isKeptAwake)
        // It goes on asking, attempt after attempt.
        for _ in 0..<3 {
            phone.isKeptAwake = false
            night.run(seconds: 5)
            #expect(!controller.isRecording)
            #expect(phone.isKeptAwake)
        }
        phone.activationFails = false
        night.run(seconds: 6)
        #expect(controller.isRecording)
        #expect(!phone.isKeptAwake)
    }

    /// A microphone that needs a few seconds is noticed without another start.
    @Test func aSlowMicrophoneIsNoticed() async {
        await night.begin()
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
        phone.notifyRoute()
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
            "start noise=-40.0 check=-50.0 tone=-56.0 volume=0.50 check-volume=0.50 tones-in=10800"
                + " mono=false output=BluetoothA2DPOutput",
            "recording on input=MicrophoneBuiltIn",
            "noise off cause=output-change", "route reason=unknown before=none after=Speaker",
            "interruption began",
            "interruption ended", "engine-configuration", "media-reset", "recording off",
            "power battery=80% charging=true low=true", "end cause=tap",
        ] { #expect(text.contains(event)) }
        // Nothing but the two kinds of lines, with letters, digits and a few signs.
        for line in text.split(separator: "\n") {
            #expect(line.wholeMatch(of: /L,\d+\.\d,-?\d+\.\d|E,\d+\.\d,[A-Za-z0-9 =+%.-]+/) != nil)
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
        #expect(NightFile.flushInterval <= 5)
        let file = NightFile(folder: night.folder, start: .now, flushInterval: 0.2) { _ in }
        file.add([Level(start: .now, dBFS: -50)])
        try await Task.sleep(for: .milliseconds(300))
        file.add([Level(start: .now, dBFS: -51)])
        #expect(night.text(file).contains("-50.0"))
    }

    /// The clock of these tests stands still, so both nights start in the same second.
    @Test func nightsInTheSameSecondKeepTheirFiles() async throws {
        await night.begin()
        let first = try #require(controller.file)
        controller.end()
        let before = night.text(first)
        #expect(before.contains("end cause=tap"))
        await night.begin(-50)
        let second = try #require(controller.file)
        #expect(night.text(second).contains("start noise=-50.0"))
        #expect(second.url != first.url)
        #expect(night.text(first) == before)
    }

    /// Even a file that has the name of this night's file is left alone.
    @Test func aFileFromBeforeIsNeverChanged() throws {
        let file = NightFile(folder: night.folder, start: .now) { _ in }
        try FileManager.default.createDirectory(at: night.folder, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: file.url)
        file.add("start", at: .now)
        #expect(night.text(file) == "old")
    }

    /// `check-privacy.sh` refuses `.csv` files anywhere outside the made-up nights.
    @Test func nightFilesAreRefusedByThePrivacyCheck() async throws {
        await night.start()
        _ = night.text(controller.file)
        let names = try FileManager.default.contentsOfDirectory(atPath: night.folder.path)
        #expect(!names.isEmpty)
        #expect(names.allSatisfy { $0.hasSuffix(".csv") })
    }

    @Test(
        .enabled(
            if: ProcessInfo.processInfo.environment["SIMULATOR_UDID"] == nil,
            "The simulator reports no file protection. For the iPhone, task 3."))
    func filesHaveTheDefaultProtection() async throws {
        await night.start()
        #expect(!night.text(controller.file).isEmpty)
        let file = try #require(controller.file)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
        let protection = attributes[.protectionKey] as? FileProtectionType
        #expect(protection == .completeUntilFirstUserAuthentication)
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

    /// Breaks or repairs the disk: while broken, a file lies where the folder should be. Files that are
    /// already open keep working.
    private func breakDisk(_ broken: Bool) throws {
        let files = FileManager.default
        let aside = night.folder.deletingLastPathComponent().appending(path: "aside")
        if broken {
            if files.fileExists(atPath: night.folder.path) {
                try files.moveItem(at: night.folder, to: aside)
            } else {
                try files.createDirectory(
                    at: night.folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            try Data().write(to: night.folder)
        } else {
            try files.removeItem(at: night.folder)
            if files.fileExists(atPath: aside.path) {
                try files.moveItem(at: aside, to: night.folder)
            }
        }
    }

    /// Waits up to 5 s.
    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func endStaysAwakeUntilTheFileIsClosed() async throws {
        await night.start()
        let file = try #require(controller.file)
        #expect(night.text(file).contains("start noise"))
        #expect(!phone.isKeptAwake)

        // A slow disk.
        let release = DispatchSemaphore(value: 0)
        file.queue.async { release.wait() }
        controller.end()
        #expect(phone.isKeptAwake)
        #expect(controller.unsavedNights == 1)
        await settle()
        #expect(phone.isKeptAwake)
        release.signal()
        try await wait { controller.unsavedNights == 0 }
        #expect(!phone.isKeptAwake)
        #expect(night.text(file).hasSuffix("end cause=tap\n"))

        // A disk that fails. The time iOS gave runs out, and the next failure asks again.
        try breakDisk(true)
        await night.begin()
        let second = try #require(controller.file)
        controller.end()
        #expect(phone.isKeptAwake)
        phone.isKeptAwake = false
        try await wait { phone.isKeptAwake }
        #expect(phone.isKeptAwake)
        #expect(controller.unsavedNights == 1)
        try breakDisk(false)
        try await wait { controller.unsavedNights == 0 }
        #expect(controller.unsavedNights == 0)
        #expect(!phone.isKeptAwake)
        #expect(night.text(second).hasSuffix("end cause=tap\n"))
    }

    @Test func anOldFileDoesNotChangeTheWarning() async throws {
        // An old night that could not be written, held back until the new one is in its file.
        try breakDisk(true)
        await night.begin()
        let old = try #require(controller.file)
        old.queue.sync {}
        await settle()
        #expect(controller.writingFails)
        let release = DispatchSemaphore(value: 0)
        old.queue.async { release.wait() }
        controller.end()
        #expect(!controller.writingFails)
        try breakDisk(false)
        await night.begin()
        #expect(night.text(controller.file).contains("start noise"))
        await settle()
        #expect(!controller.writingFails)

        // The old file fails again: no warning about tonight.
        try breakDisk(true)
        release.signal()
        old.queue.sync {}
        await settle()
        #expect(!controller.writingFails)
        #expect(controller.unsavedNights == 1)

        // Tonight's file fails and the old one works again: the warning stays.
        controller.end()
        await night.begin()
        controller.file?.queue.sync {}
        await settle()
        #expect(controller.writingFails)
        try breakDisk(false)
        try await wait { controller.unsavedNights == 0 }
        #expect(controller.unsavedNights == 0)
        #expect(controller.writingFails)
        #expect(night.text(old).hasSuffix("end cause=tap\n"))
    }
}
