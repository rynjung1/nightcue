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
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    /// Chooses the category, so that the outputs shown before the start are the ones a night would
    /// use. Doesn't activate the session: that waits for a tap.
    init() {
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

    var outputs: Set<Output> {
        Set(session.currentRoute.outputs.map { Output(type: $0.portType.rawValue, uid: $0.uid) })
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
        engine.prepare()
        try engine.start()
        recorder = engine
    }

    func stopRecording() {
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

    func startNoise(_ level: NoiseLevel) throws {
        stopNoise()
        let player = try NoisePlayer(level: level)
        try player.start()
        noise = player
    }

    func stopNoise() {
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
        listen(to: AVAudioSession.routeChangeNotification) { _ in .route }
        listen(to: AVAudioSession.mediaServicesWereResetNotification) { _ in .mediaServicesReset }
        listen(to: AVAudioSession.interruptionNotification) { note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            // Anything that isn't clearly an end counts as a beginning.
            return type == AVAudioSession.InterruptionType.ended.rawValue
                ? .interruptionEnded : .interruptionBegan
        }
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil
        ) { [weak self] note in
            guard let engine = note.object as? AVAudioEngine else { return }
            let id = ObjectIdentifier(engine)
            DispatchQueue.main.async { self?.engineChanged(id) }
        }
    }

    /// Passes a notification on without waiting. Waiting for the main thread could lock up with an
    /// engine that the main thread is stopping.
    private func listen(
        to name: Notification.Name, as change: @escaping @Sendable (Notification) -> AudioChange
    ) {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
            [weak self] note in
            let change = change(note)
            DispatchQueue.main.async { self?.onChange?(change) }
        }
    }

    /// Ignores engines that were already replaced.
    private func engineChanged(_ id: ObjectIdentifier) {
        let inUse = [noise?.engine, recorder].compactMap { $0 }.map { ObjectIdentifier($0) }
        if inUse.contains(id) { onChange?(.engineConfiguration) }
    }
}
