import AVFoundation
import Synchronization
import Testing
import UIKit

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
            engineInUse, otherOutput

        var cause: String {
            switch self {
            case .interruptionBegan, .unclearInterruption, .interruptionWithoutType: "interruption"
            case .mediaReset: "media-reset"
            case .engineInUse: "engine-configuration"
            case .otherOutput: "output-change"
            }
        }

        func post(engine: AVAudioEngine, route: Route) {
            switch self {
            case .interruptionBegan:
                AudioSystemTests.postInterruption(AVAudioSession.InterruptionType.began.rawValue)
            case .unclearInterruption: AudioSystemTests.postInterruption(99)
            case .interruptionWithoutType: AudioSystemTests.postInterruption(nil)
            case .mediaReset:
                AudioSystemTests.post(AVAudioSession.mediaServicesWereResetNotification)
            case .engineInUse: AudioSystemTests.post(.AVAudioEngineConfigurationChange, engine)
            case .otherOutput:
                route.outputs = [FakeHardware.speaker]
                AudioSystemTests.post(AVAudioSession.routeChangeNotification)
            }
        }
    }

    fileprivate nonisolated static func post(
        _ name: Notification.Name, _ object: Any? = nil, _ info: [AnyHashable: Any]? = nil
    ) {
        NotificationCenter.default.post(name: name, object: object, userInfo: info)
    }

    fileprivate nonisolated static func postInterruption(_ type: UInt?) {
        post(
            AVAudioSession.interruptionNotification, nil,
            type.map { [AVAudioSessionInterruptionTypeKey: $0] })
    }

    /// Posts from another thread and holds the main thread until that is done. False if it takes 5 s.
    private func postWhileMainIsBlocked(_ notice: Notice, engine: AVAudioEngine, route: Route)
        -> Bool
    {
        // Only passed on as the sender of the notification.
        nonisolated(unsafe) let engine = engine
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            notice.post(engine: engine, route: route)
            done.signal()
        }
        return done.wait(timeout: .now() + 5) == .success
    }

    /// A real check, answered right away, and a night at -160 dBFS: nothing that a person could hear.
    private func startSilentNight(_ controller: NightController) async {
        await controller.startCheck()
        controller.heard()
        await controller.start(noiseLevel: -160)
    }

    // MARK: From notifications to silence

    @Test(arguments: Notice.allCases) func aNoticeSwitchesTheRealNoiseOff(notice: Notice)
        async throws
    {
        let phone = PhoneWithoutMicrophone()
        let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let controller = NightController(hardware: phone, folder: folder)
        await startSilentNight(controller)
        await settle()
        #expect(controller.noise == .playing)
        let engine = try #require(phone.system.sound?.engine)
        #expect(engine.isRunning)

        // Neither the end of an interruption nor a route notification with the same outputs matters.
        Self.postInterruption(AVAudioSession.InterruptionType.ended.rawValue)
        Self.post(AVAudioSession.routeChangeNotification)
        await settle()
        #expect(controller.noise == .playing)
        #expect(engine.isRunning)

        notice.post(engine: engine, route: phone.route)
        await settle()
        #expect(controller.noise == .silenced(cause: notice.cause))
        #expect(!engine.isRunning)
        #expect(phone.system.sound == nil)

        Self.postInterruption(AVAudioSession.InterruptionType.ended.rawValue)
        await settle()
        #expect(!engine.isRunning)
        #expect(phone.system.sound == nil)
        controller.end()
    }

    @Test(arguments: Notice.allCases) func stopDoesNotWaitForTheMainThread(notice: Notice)
        async throws
    {
        let phone = PhoneWithoutMicrophone()
        let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let controller = NightController(hardware: phone, folder: folder)
        await startSilentNight(controller)
        await settle()
        let file = try #require(controller.file)
        let player = try #require(phone.system.sound)

        // The same outputs, also from another thread, silence nothing.
        Self.post(AVAudioSession.routeChangeNotification)
        #expect(!player.renderer.isSilenced)

        // From here to `settle` the main thread does nothing else, so the controller can't know yet.
        #expect(postWhileMainIsBlocked(notice, engine: player.engine, route: phone.route))
        #expect(player.renderer.isSilenced)
        #expect(controller.noise == .playing)

        // Even if the outputs are back by then, the controller comes to the same result.
        phone.route.outputs = [FakeHardware.earbuds]
        await settle()
        #expect(controller.noise == .silenced(cause: notice.cause))
        #expect(phone.system.sound == nil)
        file.queue.sync {}
        let text = try String(contentsOf: file.url, encoding: .utf8)
        #expect(text.contains("noise off cause=\(notice.cause)"))
        controller.end()
    }

    /// The same for the tone of a check, which also stops when the app leaves the front.
    @Test(arguments: Notice.allCases) func checkStopsWithoutTheMainThread(notice: Notice)
        async throws
    {
        let phone = PhoneWithoutMicrophone()
        let controller = NightController(hardware: phone, folder: .temporaryDirectory)
        await controller.startCheck()
        await settle()
        #expect(controller.isChecking)
        let player = try #require(phone.system.sound)
        #expect(!player.renderer.isSilenced)
        #expect(postWhileMainIsBlocked(notice, engine: player.engine, route: phone.route))
        #expect(player.renderer.isSilenced)
        controller.heard()
        #expect(controller.checkResult == nil)
        await settle()
        #expect(!controller.isChecking)
        #expect(phone.system.sound == nil)
    }

    @Test func leavingTheAppOrAnotherVolumeStopsOnlyACheck() async throws {
        for isCheck in [true, false] {
            for change in 0..<2 {
                let system = AudioSystem()
                let terms = system.watchTerms(forCheck: isCheck)
                if isCheck {
                    try system.startTone()
                } else {
                    try system.startNoise(try #require(NoiseLevel(-160)))
                }
                system.report(.volume(terms.volume))
                #expect(system.sound?.renderer.isSilenced == false)
                if change == 0 {
                    Self.post(UIApplication.willResignActiveNotification)
                } else {
                    system.report(.volume(terms.volume + 0.1))
                }
                #expect(system.sound?.renderer.isSilenced == isCheck)
                system.stopSound()
                system.deactivateSession()
            }
        }
    }

    /// The change comes after the terms were read and before the sound starts.
    @Test(arguments: Notice.allCases, [true, false])
    func changeDuringTheStartStaysSilent(notice: Notice, isCheck: Bool) async throws {
        let phone = PhoneWithoutMicrophone()
        let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let controller = NightController(hardware: phone, folder: folder)
        if !isCheck {
            await controller.startCheck()
            controller.heard()
        }
        phone.duringStart = { engine in notice.post(engine: engine, route: phone.route) }
        if isCheck {
            await controller.startCheck()
        } else {
            await controller.start(noiseLevel: -160)
        }
        #expect(phone.wasSilentAtStart == true)
        await settle()
        #expect(phone.system.sound == nil)
        #expect(!controller.isChecking)
        #expect(controller.checkResult == nil)
        if !isCheck { #expect(controller.noise == .silenced(cause: notice.cause)) }
        controller.end()
    }

    /// A sound that is silenced before its start gives nothing but zeros.
    @Test func aBrokenWatchLetsNothingOut() throws {
        for isCheck in [true, false] {
            for breaks in [true, false] {
                let sound = SoundSwitch()
                sound.watch(
                    SoundTerms(outputs: [FakeHardware.earbuds], volume: 0.5, isCheck: isCheck))
                sound.silence(for: breaks ? .interruptionBegan : .interruptionEnded)
                let player =
                    isCheck
                    ? try offlineTone()
                    : try offlinePlayer(try #require(NoiseLevel(-30)), sampleRate: 48_000)
                sound.use(player.renderer, engine: ObjectIdentifier(player.engine))
                let samples = try render(player, frames: 48_000)
                #expect(samples.count == 48_000)
                #expect(samples.allSatisfy { $0 == 0 } == breaks)
            }
        }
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
        let route = AudioChange.route(system.outputs)
        #expect(changes.contains(route))
        #expect(
            changes.filter { $0 != route } == [
                .interruptionBegan, .interruptionEnded, .interruptionBegan, .interruptionBegan,
                .mediaServicesReset,
            ])
    }

    @Test func onlyAnEngineInUseCounts() async throws {
        let system = AudioSystem()
        var count = 0
        system.onChange = { if $0 == .engineConfiguration { count += 1 } }
        _ = system.watchTerms(forCheck: false)
        try system.startNoise(try #require(NoiseLevel(-160)))
        let first = try #require(system.sound?.engine)
        await settle()
        #expect(count == 0)

        Self.post(.AVAudioEngineConfigurationChange, AVAudioEngine())
        Self.post(.AVAudioEngineConfigurationChange)
        await settle()
        #expect(count == 0)
        #expect(system.sound?.renderer.isSilenced == false)
        Self.post(.AVAudioEngineConfigurationChange, first)
        await settle()
        #expect(count == 1)

        // Replaced, then stopped: a late notice from an old engine means nothing.
        _ = system.watchTerms(forCheck: false)
        try system.startNoise(try #require(NoiseLevel(-160)))
        let second = try #require(system.sound?.engine)
        #expect(!first.isRunning)
        Self.post(.AVAudioEngineConfigurationChange, first)
        await settle()
        #expect(count == 1)
        #expect(system.sound?.renderer.isSilenced == false)
        system.stopSound()
        #expect(!second.isRunning)
        Self.post(.AVAudioEngineConfigurationChange, second)
        await settle()
        #expect(count == 1)
        system.deactivateSession()
    }
}

/// The outputs that a test pretends to have, readable from any thread.
final class Route: Sendable {
    private let current = Mutex<Set<Output>>([FakeHardware.earbuds])
    var outputs: Set<Output> {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }
}

/// The real phone, except for the microphone, the outputs and the question whether the app is in front.
@MainActor
private final class PhoneWithoutMicrophone: NightHardware {
    let route = Route()
    let system: AudioSystem

    init() { system = AudioSystem { [route] in route.outputs } }

    var microphonePermission: MicrophonePermission { .granted }
    func askForMicrophone() async {}
    var isInForeground: Bool { true }
    var isRecordingEngineRunning = false
    /// Runs while the recording starts, so after the terms were read, with an engine that counts as the
    /// recording's.
    var duringStart: (@MainActor (AVAudioEngine) -> Void)?
    private let recorder = AVAudioEngine()
    private(set) var wasSilentAtStart: Bool?

    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws {
        isRecordingEngineRunning = true
        system.soundSwitch.useRecorder(ObjectIdentifier(recorder))
        let hook = duringStart
        duringStart = nil  // only once, not at a restart
        hook?(recorder)
    }
    func stopRecording() {
        isRecordingEngineRunning = false
        system.soundSwitch.useRecorder(nil)
    }

    var outputs: Set<Output> { system.outputs }
    var inputTypes: [String] { system.inputTypes }
    var power: Power { system.power }
    func activateSession() throws { try system.activateSession() }
    func deactivateSession() { system.deactivateSession() }
    var outputVolume: Float { system.outputVolume }
    var isOtherAudioPlaying: Bool { false }
    func watchTerms(forCheck: Bool) -> SoundTerms { system.watchTerms(forCheck: forCheck) }
    func startNoise(_ level: NoiseLevel) throws {
        try system.startNoise(level)
        wasSilentAtStart = system.sound?.renderer.isSilenced
    }
    func startTone() throws {
        try system.startTone()
        wasSilentAtStart = system.sound?.renderer.isSilenced
    }
    var isToneSounding: Bool { system.isToneSounding }
    func toneHeard() -> Double? { system.toneHeard() }
    func stopSound() { system.stopSound() }
    func keepAwake(_ on: Bool) { system.keepAwake(on) }
    var onChange: (@MainActor (AudioChange) -> Void)? {
        get { system.onChange }
        set { system.onChange = newValue }
    }
}
