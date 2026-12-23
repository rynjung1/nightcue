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
            engineInUse, otherOutput, louderVolume, monoAudio

        var cause: String {
            switch self {
            case .interruptionBegan, .unclearInterruption, .interruptionWithoutType: "interruption"
            case .mediaReset: "media-reset"
            case .engineInUse: "engine-configuration"
            case .otherOutput: "output-change"
            case .louderVolume: "volume-above-check"
            case .monoAudio: "mono-audio-change"
            }
        }

        /// What the app makes of it.
        var change: AudioChange {
            switch self {
            case .interruptionBegan, .unclearInterruption, .interruptionWithoutType:
                .interruptionBegan
            case .mediaReset: .mediaServicesReset
            case .engineInUse: .engineConfiguration
            case .otherOutput: .route([FakeHardware.speaker])
            case .louderVolume: .volume(0.6)
            case .monoAudio: .monoAudio(true)
            }
        }

        /// The volume can't be changed on the simulator, so it is reported as its observer does.
        func post(engine: AVAudioEngine, route: Route, system: AudioSystem) {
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
            case .louderVolume:
                route.volume = 0.6
                system.report(.volume(0.6))
            case .monoAudio:
                route.isMonoAudio = true
                AudioSystemTests.post(UIAccessibility.monoAudioStatusDidChangeNotification)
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
    private func postWhileMainIsBlocked(
        _ notice: Notice, engine: AVAudioEngine, on phone: PhoneWithoutMicrophone
    ) -> Bool {
        let (route, system) = (phone.route, phone.system)
        // Only passed on as the sender of the notification.
        nonisolated(unsafe) let engine = engine
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            notice.post(engine: engine, route: route, system: system)
            done.signal()
        }
        return done.wait(timeout: .now() + 5) == .success
    }

    /// A real check, answered right away, and a night at -160 dBFS: nothing that a person could hear.
    private func startSilentNight(_ controller: NightController) async {
        await controller.startCheck()
        controller.heard()
        await startNight(controller)
    }

    /// With tones in 2 hours, so that none is due during a test.
    private func startNight(_ controller: NightController) async {
        let time = Calendar.current.dateComponents([.hour, .minute], from: .now + 7_200)
        await controller.start(
            noiseLevel: -160,
            toneTime: ToneTime(hour: time.hour ?? 0, minute: time.minute ?? 0))
    }

    private static func terms(isCheck: Bool) -> SoundTerms {
        SoundTerms(
            outputs: [FakeHardware.earbuds], volume: 0.5, isMonoAudio: false, isCheck: isCheck)
    }

    private func startSilence(_ system: AudioSystem) throws {
        try system.startNight(
            try #require(NoiseLevel(-160)),
            tone: try #require(NightToneLevel(check: -160, outputs: [])))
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

        notice.post(engine: engine, route: phone.route, system: phone.system)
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
        #expect(postWhileMainIsBlocked(notice, engine: player.engine, on: phone))
        #expect(player.renderer.isSilenced)
        #expect(controller.noise == .playing)

        // Even if the outputs are back by then, the controller comes to the same result.
        phone.route.outputs = [FakeHardware.earbuds]
        phone.route.volume = 0.5
        phone.route.isMonoAudio = false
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
        #expect(postWhileMainIsBlocked(notice, engine: player.engine, on: phone))
        #expect(player.renderer.isSilenced)
        controller.heard()
        #expect(controller.checkResult == nil)
        await settle()
        #expect(!controller.isChecking)
        #expect(phone.system.sound == nil)
    }

    @Test func leavingTheAppOrALowerVolumeStopsOnlyACheck() async throws {
        for isCheck in [true, false] {
            for change in 0..<2 {
                let system = AudioSystem()
                let terms = Self.terms(isCheck: isCheck)
                system.watch(terms)
                if isCheck {
                    try system.startTone()
                } else {
                    try startSilence(system)
                }
                system.report(.volume(terms.volume))
                #expect(system.sound?.renderer.isSilenced == false)
                if change == 0 {
                    Self.post(UIApplication.willResignActiveNotification)
                } else {
                    system.report(.volume(terms.volume - 0.1))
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
        phone.duringStart = { engine in
            notice.post(engine: engine, route: phone.route, system: phone.system)
        }
        if isCheck {
            await controller.startCheck()
        } else {
            await startNight(controller)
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
                sound.watch(Self.terms(isCheck: isCheck))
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

    /// Every cause, while a tone sounds and while one is still to come, with the main thread blocked.
    @Test(arguments: Notice.allCases, [true, false])
    func everyStopAlsoStopsTheTones(notice: Notice, isSounding: Bool) async throws {
        // On the real system: from the notification on, no tone is accepted.
        let phone = PhoneWithoutMicrophone()
        let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let controller = NightController(hardware: phone, folder: folder)
        await startSilentNight(controller)
        await settle()
        let real = try #require(phone.system.sound)
        if isSounding { #expect(phone.system.playNightTone()) }
        #expect(postWhileMainIsBlocked(notice, engine: real.engine, on: phone))
        #expect(!phone.system.playNightTone())
        await settle()
        #expect(!phone.system.playNightTone())
        controller.end()

        // On rendered audio, through the same switch.
        let sound = SoundSwitch()
        sound.watch(Self.terms(isCheck: false))
        let player = try offlinePlayer(try #require(NoiseLevel(-160)), sampleRate: 48_000)
        let renderer = try #require(player.renderer as? NightRenderer)
        sound.use(renderer, engine: ObjectIdentifier(player.engine))
        if isSounding { #expect(renderer.playTone()) }
        let before = levels(try renderSum(player, frames: 24_000), rate: 48_000)
        #expect(((before.last ?? 0) > -51) == isSounding)
        if !isSounding { #expect(renderer.playTone()) }  // asked for, but not rendered yet
        sound.silence(for: notice.change)
        #expect(!renderer.playTone())
        let after = try renderSum(player, frames: 48_000 * 3)
        #expect(after.dropFirst(2_400).allSatisfy { $0 == 0 })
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
        #expect(changes.contains(.route(system.outputs)))
        #expect(
            changes.filter { if case .route = $0 { false } else { true } } == [
                .interruptionBegan, .interruptionEnded, .interruptionBegan, .interruptionBegan,
                .mediaServicesReset,
            ])
    }

    @Test func routeNoticesCarryTheirReasonAndTheTypesBefore() async {
        let system = AudioSystem()
        var changes: [AudioChange] = []
        system.onChange = { changes.append($0) }
        let route = AVAudioSession.sharedInstance().currentRoute
        #expect(!route.outputs.isEmpty)
        Self.post(
            AVAudioSession.routeChangeNotification, nil,
            [
                AVAudioSessionRouteChangeReasonKey:
                    AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue,
                AVAudioSessionRouteChangePreviousRouteKey: route,
            ])
        await settle()
        let types = route.outputs.map(\.portType.rawValue)
        #expect(
            changes.contains(.route(system.outputs, reason: "old-device-gone", before: types)))
    }

    /// With a made-up latency and buffer, the answer is the level of that much earlier.
    @Test func theRealDelayIsSubtracted() async throws {
        var readings = PhoneReadings()
        readings.outputLatency = { 0.5 }
        readings.bufferDuration = { 0.3 }
        let system = AudioSystem(readings: readings)
        system.watch(
            SoundTerms(
                outputs: system.outputs, volume: system.outputVolume, isMonoAudio: false,
                isCheck: true))
        try system.startTone()
        try await Task.sleep(for: .seconds(2))
        let player = try #require(system.sound)
        let renderer = try #require(player.renderer as? ToneRenderer)
        let rate = player.engine.outputNode.outputFormat(forBus: 0).sampleRate
        let frame = renderer.latestFrame
        let level = try #require(system.toneHeard())
        #expect(Double(frame) / rate > 1)
        #expect(abs(level - CheckRise(sampleRate: rate).dBFS(at: frame - Int(0.8 * rate))) < 0.2)
        system.stopSound()
        system.deactivateSession()
    }

    /// 10 ms, at every activation, and the audio starts even if iOS refuses.
    @Test func shortBuffersAreAskedFor() throws {
        // The real request.
        let session = AVAudioSession.sharedInstance()
        let real = AudioSystem()
        for _ in 0..<2 {
            try session.setPreferredIOBufferDuration(0.04)
            try real.activateSession()
            #expect(abs(session.preferredIOBufferDuration - 0.01) < 0.0001)
            #expect(!real.isBufferRequestRefused)
        }
        #expect(real.bufferDuration == session.ioBufferDuration)
        real.deactivateSession()

        // Refused, then accepted.
        let asked = Mutex<[Double]>([])
        var readings = PhoneReadings()
        readings.askForBufferDuration = { duration in
            let count = asked.withLock {
                $0.append(duration)
                return $0.count
            }
            if count == 1 { throw AudioFailure.noOutput }
        }
        let system = AudioSystem(readings: readings)
        try system.activateSession()
        #expect(system.isBufferRequestRefused)
        system.watch(Self.terms(isCheck: false))
        try startSilence(system)
        #expect(system.sound?.engine.isRunning == true)
        system.stopSound()
        try system.activateSession()
        #expect(!system.isBufferRequestRefused)
        #expect(asked.withLock { $0 } == [0.01, 0.01])
        system.deactivateSession()
    }

    @Test func onlyAnEngineInUseCounts() async throws {
        let system = AudioSystem()
        var count = 0
        system.onChange = { if $0 == .engineConfiguration { count += 1 } }
        system.watch(Self.terms(isCheck: false))
        try startSilence(system)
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
        system.watch(Self.terms(isCheck: false))
        try startSilence(system)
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

/// What a test pretends that the phone reads, from any thread.
final class Route: Sendable {
    private struct State {
        var outputs: Set<Output> = [FakeHardware.earbuds]
        var volume: Float = 0.5
        var isMonoAudio = false
    }

    private let state = Mutex(State())
    var outputs: Set<Output> {
        get { state.withLock { $0.outputs } }
        set { state.withLock { $0.outputs = newValue } }
    }
    var volume: Float {
        get { state.withLock { $0.volume } }
        set { state.withLock { $0.volume = newValue } }
    }
    var isMonoAudio: Bool {
        get { state.withLock { $0.isMonoAudio } }
        set { state.withLock { $0.isMonoAudio = newValue } }
    }
}

/// The real phone, except for the microphone, what is in `Route`, and whether the app is in front.
@MainActor
private final class PhoneWithoutMicrophone: NightHardware {
    let route = Route()
    let system: AudioSystem

    init() {
        var readings = PhoneReadings()
        readings.outputs = { [route] in route.outputs }
        readings.volume = { [route] in route.volume }
        readings.isMonoAudio = { [route] in route.isMonoAudio }
        system = AudioSystem(readings: readings)
    }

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
    var bufferDuration: Double { system.bufferDuration }
    var isBufferRequestRefused: Bool { system.isBufferRequestRefused }
    var inputTypes: [String] { system.inputTypes }
    var power: Power { system.power }
    func activateSession() throws { try system.activateSession() }
    func deactivateSession() { system.deactivateSession() }
    var outputVolume: Float { system.outputVolume }
    var isOtherAudioPlaying: Bool { false }
    var isMonoAudio: Bool { system.isMonoAudio }
    func watch(_ terms: SoundTerms) { system.watch(terms) }
    func startNight(_ noise: NoiseLevel, tone: NightToneLevel) throws {
        try system.startNight(noise, tone: tone)
        wasSilentAtStart = system.sound?.renderer.isSilenced
    }
    func playNightTone() -> Bool { system.playNightTone() }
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
