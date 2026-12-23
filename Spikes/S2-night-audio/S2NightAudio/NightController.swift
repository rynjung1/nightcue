import Foundation
import Observation
import Synchronization

enum AudioFailure: Error { case noInput, noOutput }

enum MicrophonePermission: Sendable { case notAsked, denied, granted }

/// One output of the audio route. Its name is never read; its UID is only compared, never written.
struct Output: Hashable, Sendable {
    var type: String
    var uid: String
}

struct Power: Equatable, Sendable {
    /// 0...1, or below 0 if unknown.
    var battery: Float
    var isCharging: Bool
    var isLowPowerMode: Bool
}

/// What the phone reports about its audio.
enum AudioChange: Equatable, Sendable {
    /// A route notification, with the outputs at that moment. They may still be the same.
    case route(Set<Output>)
    case interruptionBegan
    case interruptionEnded
    /// An audio engine that is in use stopped because its hardware changed.
    case engineConfiguration
    case mediaServicesReset

    /// Why this change silences a night that started on these outputs, or nil if it doesn't. The one
    /// rule for both the controller and `NoiseSwitch`, so that they can't disagree.
    func stopCause(startedOn outputs: Set<Output>) -> String? {
        switch self {
        case .route(let now): now == outputs ? nil : "output-change"
        case .interruptionBegan: "interruption"
        case .interruptionEnded: nil
        case .engineConfiguration: "engine-configuration"
        case .mediaServicesReset: "media-reset"
        }
    }
}

/// The phone, as the night needs it. Tests use a fake.
@MainActor
protocol NightHardware: AnyObject {
    var microphonePermission: MicrophonePermission { get }
    func askForMicrophone() async
    var isInForeground: Bool { get }
    var outputs: Set<Output> { get }
    var inputTypes: [String] { get }
    var power: Power { get }
    /// Sets up the audio session and activates it.
    func activateSession() throws
    func deactivateSession()
    /// Starts a new recording in place of any old one. `onLevels` may be called on any thread.
    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws
    func stopRecording()
    var isRecordingEngineRunning: Bool { get }
    /// Starts the noise. A change that stops a night on these outputs silences it by itself, without
    /// waiting for the main thread, and is always reported through `onChange` too.
    func startNoise(_ level: NoiseLevel, on outputs: Set<Output>) throws
    /// Silences the noise at once and throws its player away.
    func stopNoise()
    /// Asks iOS for a little time while no audio keeps the app awake.
    func keepAwake(_ on: Bool)
    var onChange: (@MainActor (AudioChange) -> Void)? { get set }
}

/// Runs one night at a time. Only `start`, called by a tap, ever starts the noise.
@MainActor
@Observable
final class NightController {
    static let longestNight = 12.0 * 3600
    /// No levels for this long means that the recording is lost.
    static let silenceLimit = 3.0
    static let retryInterval = 5.0
    static let powerInterval = 300.0

    enum NoiseState: Equatable { case off, playing, silenced(cause: String) }

    private(set) var isRunning = false
    private(set) var noise = NoiseState.off
    private(set) var isRecording = false
    /// Whether tonight's file can't be written.
    private(set) var writingFails = false
    /// How many ended nights still have lines that are not in their file.
    private(set) var unsavedNights = 0
    private(set) var outputTypes: [String] = []
    /// Why the last start did nothing, or how the night ended.
    private(set) var message: String?

    @ObservationIgnored private(set) var file: NightFile?
    @ObservationIgnored private let hardware: any NightHardware
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let flushInterval: Double
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let uptime: @Sendable () -> TimeInterval
    /// Counts the starts, so that a report about an old file isn't taken for one about tonight's.
    @ObservationIgnored private var nightNumber = 0
    @ObservationIgnored private var waitsForRecording = false
    @ObservationIgnored private var startedAt = 0.0
    @ObservationIgnored private var startOutputs: Set<Output> = []
    @ObservationIgnored private var lastOutputs: Set<Output> = []
    @ObservationIgnored private var lastPower: Power?
    @ObservationIgnored private var lastPowerAt = 0.0
    @ObservationIgnored private var lastAttempt = 0.0
    @ObservationIgnored private var arrivals = Arrivals()

    /// Starts nothing. `uptime` is a clock that never jumps, for every interval.
    init(
        hardware: any NightHardware, folder: URL, flushInterval: Double = NightFile.flushInterval,
        now: @escaping () -> Date = Date.init,
        uptime: @escaping @Sendable () -> TimeInterval = {
            Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9
        }
    ) {
        self.hardware = hardware
        self.folder = folder
        self.flushInterval = flushInterval
        self.now = now
        self.uptime = uptime
        showOutputs()
        hardware.onChange = { [weak self] change in self?.handle(change) }
    }

    // MARK: Taps

    /// Starts a night, or starts nothing at all and says why.
    func start(noiseLevel: Double) async {
        guard !isRunning else { return }
        switch hardware.microphonePermission {
        case .granted: break
        case .denied:
            message = "No microphone permission. Allow it in Settings, then tap Start."
            return
        case .notAsked:
            await hardware.askForMicrophone()
            message =
                hardware.microphonePermission == .granted
                ? "Microphone allowed. Tap Start again." : "Nothing starts without the microphone."
            return
        }
        guard hardware.isInForeground else { return }
        guard let level = NoiseLevel(noiseLevel) else {
            message = "That noise level is not allowed."
            return
        }
        begin(level)
    }

    /// Ends the night.
    func end() { end(cause: "tap") }

    // MARK: The night

    private func begin(_ level: NoiseLevel) {
        let time = now()
        nightNumber += 1
        let file = NightFile(folder: folder, start: time, flushInterval: flushInterval) {
            [weak self, nightNumber] fails in
            DispatchQueue.main.async { self?.writingReport(fails: fails, night: nightNumber) }
        }
        self.file = file
        startedAt = uptime()
        do {
            try hardware.activateSession()
            startOutputs = hardware.outputs
            lastOutputs = startOutputs
            // The recording comes first, so that its start can't disturb the noise.
            try startRecording()
            try hardware.startNoise(level, on: startOutputs)
        } catch {
            hardware.stopNoise()
            hardware.stopRecording()
            hardware.deactivateSession()
            self.file = nil
            message = "The audio could not start."
            return
        }
        isRunning = true
        isRecording = false
        noise = .playing
        message = nil
        writingFails = false
        log("start noise=\(level.dBFS) output=\(types(startOutputs))")
        lastPower = nil
        logPowerIfDue()
        // The outputs may have changed while the audio started.
        handle(.route(hardware.outputs))
    }

    private func end(cause: String) {
        guard isRunning else { return }
        isRunning = false
        // Without audio iOS may suspend the app at any moment, so ask for time first.
        waitsForRecording = false
        unsavedNights += 1
        updateAwake()
        hardware.stopNoise()
        hardware.stopRecording()
        hardware.deactivateSession()
        noise = .off
        isRecording = false
        writingFails = false
        message = "The night has ended (\(cause))."
        logPower()
        log("end cause=\(cause)")
        file?.close { [weak self] in
            DispatchQueue.main.async { self?.nightSaved() }
        }
        file = nil
    }

    /// Called every second while the app runs. Does nothing outside a night.
    func tick() {
        guard isRunning else { return }
        guard uptime() - startedAt < Self.longestNight else {
            end(cause: "12-hours")
            return
        }
        if let latest = arrivals.latest, uptime() - latest < Self.silenceLimit {
            if !isRecording {
                isRecording = true
                waitsForRecording = false
                updateAwake()
                log("recording on input=\(hardware.inputTypes.joined(separator: "+"))")
            }
        } else {
            recordingLost()
            if uptime() - lastAttempt >= Self.retryInterval { restartRecording() }
        }
        logPowerIfDue()
        file?.flushIfDue()
    }

    /// Handles what the phone reports. Silencing always comes before anything else.
    func handle(_ change: AudioChange) {
        guard isRunning else {
            showOutputs()
            return
        }
        if let cause = change.stopCause(startedOn: startOutputs) { silence(cause: cause) }
        switch change {
        case .route(let outputs):
            guard outputs != lastOutputs else { return }
            lastOutputs = outputs
            showOutputs()
            log("output now=\(types(outputs))")
            if !hardware.isRecordingEngineRunning { restartRecording() }
        case .engineConfiguration:
            log("engine-configuration")
            if !hardware.isRecordingEngineRunning { restartRecording() }
        case .interruptionBegan:
            log("interruption began")
            hardware.stopRecording()
            recordingLost()
            arrivals = Arrivals()
            waitForRecording()
            // Leave the audio to the alarm or call for a moment. `tick` tries again.
            lastAttempt = uptime()
        case .interruptionEnded:
            log("interruption ended")
            if !isRecording { restartRecording() }
        case .mediaServicesReset:
            log("media-reset")
            restartRecording()
        }
    }

    /// Silences the noise until a person taps Start for a new night.
    private func silence(cause: String) {
        guard noise == .playing else { return }
        hardware.stopNoise()
        noise = .silenced(cause: cause)
        log("noise off cause=\(cause)")
    }

    // MARK: Recording

    private func startRecording() throws {
        lastAttempt = uptime()
        // New for each attempt, so that late levels of an old recording don't count.
        let arrivals = Arrivals()
        self.arrivals = arrivals
        try hardware.startRecording { [file, uptime] levels in
            arrivals.note(at: uptime())
            file?.add(levels)
        }
    }

    private func restartRecording() {
        recordingLost()
        // At every attempt: the time iOS gave after the loss may have run out by now.
        waitForRecording()
        do {
            try hardware.activateSession()
            try startRecording()
        } catch {
            // `tick` tries again.
            hardware.stopRecording()
        }
    }

    private func recordingLost() {
        guard isRecording else { return }
        // Levels from before the loss don't count as a sign that the recording is back.
        arrivals = Arrivals()
        isRecording = false
        waitForRecording()
        log("recording off")
    }

    private func waitForRecording() {
        waitsForRecording = true
        updateAwake()
    }

    /// Asks again each time, because the time iOS gave before may have run out.
    private func updateAwake() { hardware.keepAwake(waitsForRecording || unsavedNights > 0) }

    // MARK: Log and screen

    private func log(_ event: String) { file?.add(event, at: now()) }

    /// Port types only. Names and UIDs never reach the file.
    private func types(_ outputs: Set<Output>) -> String {
        outputs.isEmpty ? "none" : outputs.map(\.type).sorted().joined(separator: "+")
    }

    /// Every 5 minutes, and whenever charging or Low Power Mode changes.
    private func logPowerIfDue() {
        let power = hardware.power
        if let last = lastPower, last.isCharging == power.isCharging,
            last.isLowPowerMode == power.isLowPowerMode,
            uptime() - lastPowerAt < Self.powerInterval
        {
            return
        }
        logPower()
    }

    private func logPower() {
        let power = hardware.power
        lastPower = power
        lastPowerAt = uptime()
        let battery = power.battery < 0 ? "unknown" : "\(Int((power.battery * 100).rounded()))%"
        log("power battery=\(battery) charging=\(power.isCharging) low=\(power.isLowPowerMode)")
    }

    private func showOutputs() { outputTypes = hardware.outputs.map(\.type).sorted() }

    private func writingReport(fails: Bool, night: Int) {
        if isRunning, night == nightNumber {
            if writingFails != fails { writingFails = fails }
        } else if fails {
            updateAwake()
        }
    }

    private func nightSaved() {
        unsavedNights -= 1
        updateAwake()
    }
}

/// When the levels of one recording last arrived, on the `uptime` clock.
private final class Arrivals: Sendable {
    private let time = Mutex<TimeInterval?>(nil)

    var latest: TimeInterval? { time.withLock { $0 } }

    func note(at uptime: TimeInterval) { time.withLock { $0 = uptime } }
}
