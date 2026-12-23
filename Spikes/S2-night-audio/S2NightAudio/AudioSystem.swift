import AVFoundation
import Synchronization
import UIKit

/// The real phone. The only place that touches the audio session.
@MainActor
final class AudioSystem: NightHardware {
    var onChange: (@MainActor (AudioChange) -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private(set) var noise: NoisePlayer?
    private var recorder: AVAudioEngine?
    private let noiseSwitch = NoiseSwitch()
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
        noiseSwitch.useRecorder(ObjectIdentifier(engine))
        engine.prepare()
        try engine.start()
    }

    func stopRecording() {
        noiseSwitch.useRecorder(nil)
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

    // MARK: Noise

    func startNoise(_ level: NoiseLevel, on outputs: Set<Output>) throws {
        stopNoise()
        let player = try NoisePlayer(level: level)
        // On the switch before its first sound. If it fails, the caller stops it.
        noise = player
        noiseSwitch.use(player.renderer, engine: ObjectIdentifier(player.engine), on: outputs)
        try player.start()
    }

    func stopNoise() {
        noiseSwitch.clear()
        noise?.stop()
        noise = nil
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
        listen(to: .AVAudioEngineConfigurationChange) { [noiseSwitch] note in
            // Engines that were already replaced don't count.
            guard let engine = note.object as? AVAudioEngine,
                noiseSwitch.isInUse(ObjectIdentifier(engine))
            else { return nil }
            return .engineConfiguration
        }
    }

    /// Silences the noise on the thread that brings the notification, and then tells the controller.
    /// Never waits for the main thread: that could lock up with an engine it is stopping.
    private func listen(
        to name: Notification.Name, as change: @escaping @Sendable (Notification) -> AudioChange?
    ) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
            [weak self, noiseSwitch] note in
            guard let change = change(note) else { return }
            noiseSwitch.silence(for: change)
            DispatchQueue.main.async { self?.onChange?(change) }
        }
    }
}

/// Lets a notification silence the noise from any thread. It can't start anything.
final class NoiseSwitch: Sendable {
    private struct Playing {
        var renderer: NoiseRenderer
        var engine: ObjectIdentifier
        var outputs: Set<Output>
    }

    private struct State {
        var playing: Playing?
        var recorder: ObjectIdentifier?
    }

    private let state = Mutex(State())

    func use(_ renderer: NoiseRenderer, engine: ObjectIdentifier, on outputs: Set<Output>) {
        state.withLock {
            $0.playing = Playing(renderer: renderer, engine: engine, outputs: outputs)
        }
    }

    func clear() { state.withLock { $0.playing = nil } }

    func useRecorder(_ engine: ObjectIdentifier?) { state.withLock { $0.recorder = engine } }

    func isInUse(_ engine: ObjectIdentifier) -> Bool {
        state.withLock { $0.playing?.engine == engine || $0.recorder == engine }
    }

    func silence(for change: AudioChange) {
        state.withLock {
            guard let playing = $0.playing, change.stopCause(startedOn: playing.outputs) != nil
            else { return }
            playing.renderer.silence()
        }
    }
}
