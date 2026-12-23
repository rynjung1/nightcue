import AVFoundation
import Synchronization
import UIKit

/// The real phone. The only place that touches the audio session.
@MainActor
final class AudioSystem: NightHardware {
    var onChange: (@MainActor (AudioChange) -> Void)?

    private let session = AVAudioSession.sharedInstance()
    /// The noise or the tone. One at a time, so they can't add up.
    private(set) var sound: SoundPlayer?
    private var recorder: AVAudioEngine?
    let soundSwitch = SoundSwitch()
    private var volumeWatch: NSKeyValueObservation?
    private let readOutputs: @Sendable () -> Set<Output>
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    /// Chooses the category, so that the outputs shown before the start are the ones a night would
    /// use. Doesn't activate the session: that waits for a tap. Tests replace `readOutputs`.
    init(readOutputs: @escaping @Sendable () -> Set<Output> = AudioSystem.currentOutputs) {
        self.readOutputs = readOutputs
        UIDevice.current.isBatteryMonitoringEnabled = true
        try? chooseCategory()
        observe()
    }

    var microphonePermission: MicrophonePermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .undetermined: .notAsked
        default: .denied
        }
    }

    func askForMicrophone() async { _ = await AVAudioApplication.requestRecordPermission() }

    var isInForeground: Bool { UIApplication.shared.applicationState == .active }

    var outputs: Set<Output> { readOutputs() }

    /// On any thread: route notifications don't arrive on the main thread.
    nonisolated static func currentOutputs() -> Set<Output> {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return Set(outputs.map { Output(type: $0.portType.rawValue, uid: $0.uid) })
    }

    var outputVolume: Float { session.outputVolume }

    var isOtherAudioPlaying: Bool { session.isOtherAudioPlaying }

    var inputTypes: [String] { session.currentRoute.inputs.map(\.portType.rawValue) }

    var power: Power {
        let state = UIDevice.current.batteryState
        return Power(
            battery: UIDevice.current.batteryLevel,
            isCharging: state == .charging || state == .full,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    // MARK: Session

    private func chooseCategory() throws {
        // Without HFP, so that Bluetooth earbuds stay an output and the phone's microphone is used.
        try session.setCategory(
            .playAndRecord, mode: .default,
            options: [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker])
    }

    func activateSession() throws {
        try chooseCategory()
        try session.setActive(true)
        if let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            // Only a wish: levels from another microphone are better than none.
            try? session.setPreferredInput(builtIn)
        }
    }

    func deactivateSession() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Recording

    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws {
        stopRecording()
        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.channelCount > 0, let meter = LevelMeter(sampleRate: format.sampleRate) else {
            throw AudioFailure.noInput
        }
        Self.tap(engine.inputNode, meter: meter, onLevels: onLevels)
        // In use from here, so that no change during its start is missed. If it fails, the caller stops it.
        recorder = engine
        soundSwitch.useRecorder(ObjectIdentifier(engine))
        engine.prepare()
        try engine.start()
    }

    func stopRecording() {
        soundSwitch.useRecorder(nil)
        recorder?.inputNode.removeTap(onBus: 0)
        recorder?.stop()
        recorder = nil
    }

    var isRecordingEngineRunning: Bool { recorder?.isRunning ?? false }

    /// Not on the main actor: an audio thread calls the block. Only numbers leave it.
    private nonisolated static func tap(
        _ input: AVAudioInputNode, meter: LevelMeter,
        onLevels: @escaping @Sendable ([Level]) -> Void
    ) {
        let meter = Mutex(meter)
        input.installTap(onBus: 0, bufferSize: 4800, format: nil) { buffer, when in
            guard let data = buffer.floatChannelData else { return }
            let count = Int(buffer.frameLength)
            // How long ago the buffer began, on the clock of the audio hardware.
            let age =
                when.isHostTimeValid
                ? AVAudioTime.seconds(forHostTime: mach_absolute_time())
                    - AVAudioTime.seconds(forHostTime: when.hostTime)
                : Double(count) / buffer.format.sampleRate
            let channels = (0..<Int(buffer.format.channelCount)).map {
                UnsafeBufferPointer(start: data[$0], count: count)
            }
            onLevels(meter.withLock { $0.add(channels, at: Date(timeIntervalSinceNow: -age)) })
        }
    }

    // MARK: Sound

    func watchTerms(forCheck: Bool) -> SoundTerms {
        let terms = SoundTerms(outputs: outputs, volume: outputVolume, isCheck: forCheck)
        soundSwitch.watch(terms)
        // A change after the reading above but before the watch may have no other witness.
        let outputsNow = outputs
        let volumeNow = outputVolume
        if outputsNow != terms.outputs { report(.route(outputsNow)) }
        if volumeNow != terms.volume { report(.volume(volumeNow)) }
        return terms
    }

    func startNoise(_ level: NoiseLevel) throws { try play(SoundPlayer.noise(level)) }

    func startTone() throws { try play(SoundPlayer.tone()) }

    private func play(_ player: SoundPlayer) throws {
        sound?.stop()
        // On the switch before its first sound. If it fails, the caller stops it.
        sound = player
        soundSwitch.use(player.renderer, engine: ObjectIdentifier(player.engine))
        try player.start()
    }

    var isToneSounding: Bool {
        guard let tone = sound?.renderer as? ToneRenderer else { return false }
        return !tone.isSilenced
    }

    func toneHeard() -> Double? {
        // What is rendered now is heard only after the latency, over Bluetooth much later.
        (sound?.renderer as? ToneRenderer)?.heard(delay: session.outputLatency)
    }

    func stopSound() {
        soundSwitch.clear()
        sound?.stop()
        sound = nil
    }

    // MARK: Staying awake

    func keepAwake(_ on: Bool) {
        if on, backgroundTask == .invalid {
            backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
                MainActor.assumeIsolated { self?.keepAwake(false) }
            }
        } else if !on, backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }

    // MARK: Notifications

    private func observe() {
        listen(to: AVAudioSession.routeChangeNotification) { [readOutputs] _ in
            .route(readOutputs())
        }
        listen(to: AVAudioSession.mediaServicesWereResetNotification) { _ in .mediaServicesReset }
        listen(to: AVAudioSession.interruptionNotification) { note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            // Anything that isn't clearly an end counts as a beginning.
            return type == AVAudioSession.InterruptionType.ended.rawValue
                ? .interruptionEnded : .interruptionBegan
        }
        listen(to: .AVAudioEngineConfigurationChange) { [soundSwitch] note in
            // Engines that were already replaced don't count.
            guard let engine = note.object as? AVAudioEngine,
                soundSwitch.isInUse(ObjectIdentifier(engine))
            else { return nil }
            return .engineConfiguration
        }
        listen(to: UIApplication.willResignActiveNotification) { _ in .leftForeground }
        volumeWatch = session.observe(\.outputVolume, options: .new) { [weak self] _, change in
            if let volume = change.newValue { self?.report(.volume(volume)) }
        }
    }

    /// Silences the sound on the thread that brings the news, and then tells the controller. Never waits
    /// for the main thread: that could lock up with an engine it is stopping.
    nonisolated func report(_ change: AudioChange) {
        soundSwitch.silence(for: change)
        DispatchQueue.main.async { self.onChange?(change) }
    }

    private func listen(
        to name: Notification.Name, as change: @escaping @Sendable (Notification) -> AudioChange?
    ) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
            [weak self] note in
            if let change = change(note) { self?.report(change) }
        }
    }
}

/// Lets a notification silence the sound from any thread. It can't start anything.
///
/// The watch begins when the terms are read, before there is a sound. A change that breaks them then
/// silences the sound before it is ever rendered.
final class SoundSwitch: Sendable {
    private struct State {
        var terms: SoundTerms?
        var isBroken = false
        var renderer: (any SoundRenderer)?
        var engine: ObjectIdentifier?
        var recorder: ObjectIdentifier?
    }

    private let state = Mutex(State())

    /// Watches the terms for the next sound.
    func watch(_ terms: SoundTerms) {
        state.withLock {
            $0.terms = terms
            $0.isBroken = false
            $0.renderer = nil
            $0.engine = nil
        }
    }

    /// Hands over the sound, before it starts. Without intact terms it is silenced right away.
    func use(_ renderer: any SoundRenderer, engine: ObjectIdentifier) {
        state.withLock {
            $0.renderer = renderer
            $0.engine = engine
            if $0.terms == nil || $0.isBroken { renderer.silence() }
        }
    }

    func clear() {
        state.withLock {
            $0.terms = nil
            $0.renderer = nil
            $0.engine = nil
        }
    }

    func useRecorder(_ engine: ObjectIdentifier?) { state.withLock { $0.recorder = engine } }

    func isInUse(_ engine: ObjectIdentifier) -> Bool {
        state.withLock { $0.engine == engine || $0.recorder == engine }
    }

    func silence(for change: AudioChange) {
        state.withLock {
            guard let terms = $0.terms, change.stopCause(under: terms) != nil else { return }
            $0.isBroken = true
            $0.renderer?.silence()
        }
    }
}
