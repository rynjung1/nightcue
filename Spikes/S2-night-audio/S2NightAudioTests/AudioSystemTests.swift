import AVFoundation
import Testing

@testable import S2NightAudio

/// The real `AudioSystem`, with notifications that the tests post themselves. Its recording is never
/// started, because that needs microphone permission.
///
/// One test at a time, and only here: every `AudioSystem` hears every notification.
@MainActor
@Suite(.serialized)
struct AudioSystemTests {
    enum Notice: CaseIterable, Sendable {
        case interruptionBegan, unclearInterruption, interruptionWithoutType, mediaReset,
            engineInUse

        var cause: String {
            switch self {
            case .interruptionBegan, .unclearInterruption, .interruptionWithoutType: "interruption"
            case .mediaReset: "media-reset"
            case .engineInUse: "engine-configuration"
            }
        }

        @MainActor
        func post(engine: AVAudioEngine) {
            switch self {
            case .interruptionBegan:
                AudioSystemTests.postInterruption(AVAudioSession.InterruptionType.began.rawValue)
            case .unclearInterruption: AudioSystemTests.postInterruption(99)
            case .interruptionWithoutType: AudioSystemTests.postInterruption(nil)
            case .mediaReset:
                AudioSystemTests.post(AVAudioSession.mediaServicesWereResetNotification)
            case .engineInUse: AudioSystemTests.post(.AVAudioEngineConfigurationChange, engine)
            }
        }
    }

    fileprivate static func post(
        _ name: Notification.Name, _ object: Any? = nil, _ info: [AnyHashable: Any]? = nil
    ) {
        NotificationCenter.default.post(name: name, object: object, userInfo: info)
    }

    fileprivate static func postInterruption(_ type: UInt?) {
        post(
            AVAudioSession.interruptionNotification, nil,
            type.map { [AVAudioSessionInterruptionTypeKey: $0] })
    }

    /// Returns once everything the notifications sent to the main queue has run.
    private func settle() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    // MARK: From notifications to silence

    @Test(arguments: Notice.allCases) func aNoticeSwitchesTheRealNoiseOff(notice: Notice)
        async throws
    {
        let phone = PhoneWithoutMicrophone()
        let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let controller = NightController(hardware: phone, folder: folder)
        await controller.start(noiseLevel: -60)
        await settle()
        #expect(controller.noise == .playing)
        let engine = try #require(phone.system.noise?.engine)
        #expect(engine.isRunning)

        // Neither the end of an interruption nor a route notification with the same outputs matters.
        Self.postInterruption(AVAudioSession.InterruptionType.ended.rawValue)
        Self.post(AVAudioSession.routeChangeNotification)
        await settle()
        #expect(controller.noise == .playing)
        #expect(engine.isRunning)

        notice.post(engine: engine)
        await settle()
        #expect(controller.noise == .silenced(cause: notice.cause))
        #expect(!engine.isRunning)
        #expect(phone.system.noise == nil)

        Self.postInterruption(AVAudioSession.InterruptionType.ended.rawValue)
        await settle()
        #expect(!engine.isRunning)
        #expect(phone.system.noise == nil)
        controller.end()
    }

    // MARK: From notifications to changes

    @Test func notificationsBecomeTheRightChange() async {
        let system = AudioSystem()
        var changes: [AudioChange] = []
        system.onChange = { changes.append($0) }
        Self.postInterruption(AVAudioSession.InterruptionType.began.rawValue)
        Self.postInterruption(AVAudioSession.InterruptionType.ended.rawValue)
        Self.postInterruption(99)
        Self.postInterruption(nil)
        Self.post(AVAudioSession.mediaServicesWereResetNotification)
        Self.post(AVAudioSession.routeChangeNotification)
        await settle()
        // The phone may add route notifications of its own.
        #expect(changes.contains(.route))
        #expect(
            changes.filter { $0 != .route } == [
                .interruptionBegan, .interruptionEnded, .interruptionBegan, .interruptionBegan,
                .mediaServicesReset,
            ])
    }

    @Test func onlyAnEngineInUseCounts() async throws {
        let system = AudioSystem()
        var count = 0
        system.onChange = { if $0 == .engineConfiguration { count += 1 } }
        try system.startNoise(try #require(NoiseLevel(-60)))
        let first = try #require(system.noise?.engine)
        await settle()
        #expect(count == 0)

        Self.post(.AVAudioEngineConfigurationChange, AVAudioEngine())
        Self.post(.AVAudioEngineConfigurationChange)
        await settle()
        #expect(count == 0)
        Self.post(.AVAudioEngineConfigurationChange, first)
        await settle()
        #expect(count == 1)

        // Replaced, then stopped: a late notice from an old engine means nothing.
        try system.startNoise(try #require(NoiseLevel(-60)))
        let second = try #require(system.noise?.engine)
        #expect(!first.isRunning)
        Self.post(.AVAudioEngineConfigurationChange, first)
        await settle()
        #expect(count == 1)
        system.stopNoise()
        #expect(!second.isRunning)
        Self.post(.AVAudioEngineConfigurationChange, second)
        await settle()
        #expect(count == 1)
        system.deactivateSession()
    }
}

/// The real phone, except for the microphone and the question whether the app is in front.
@MainActor
private final class PhoneWithoutMicrophone: NightHardware {
    let system = AudioSystem()

    var microphonePermission: MicrophonePermission { .granted }
    func askForMicrophone() async {}
    var isInForeground: Bool { true }
    var isRecordingEngineRunning = false
    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws {
        isRecordingEngineRunning = true
    }
    func stopRecording() { isRecordingEngineRunning = false }

    var outputs: Set<Output> { system.outputs }
    var inputTypes: [String] { system.inputTypes }
    var power: Power { system.power }
    func activateSession() throws { try system.activateSession() }
    func deactivateSession() { system.deactivateSession() }
    func startNoise(_ level: NoiseLevel) throws { try system.startNoise(level) }
    func stopNoise() { system.stopNoise() }
    func keepAwake(_ on: Bool) { system.keepAwake(on) }
    var onChange: (@MainActor (AudioChange) -> Void)? {
        get { system.onChange }
        set { system.onChange = newValue }
    }
}
