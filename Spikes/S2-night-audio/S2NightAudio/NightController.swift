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
    /// A route notification, with the outputs at that moment. They may still be the same. The reason
    /// and the port types before it are only for the file.
    case route(Set<Output>, reason: String = "unknown", before: [String] = [])
    case interruptionBegan
    case interruptionEnded
    /// An audio engine that is in use stopped because its hardware changed.
    case engineConfiguration
    case mediaServicesReset
    /// The volume of the phone, which may still be the same.
    case volume(Float)
    /// The Mono Audio setting, which may still be the same. Nil if it changed but can't be read.
    case monoAudio(Bool?)
    /// The app is no longer in front.
    case leftForeground

    /// Why this change silences a sound that started under these terms, or nil if it doesn't. The one
    /// rule for both the controller and `SoundSwitch`, so that they can't disagree.
    func stopCause(under terms: SoundTerms) -> String? {
        switch self {
        case .route(let now, _, _): now == terms.outputs ? nil : "output-change"
        case .volume(let now) where terms.isCheck: now == terms.volume ? nil : "volume-change"
        case .volume(let now): now <= terms.volume ? nil : "volume-above-check"
        case .monoAudio(let now): now == terms.isMonoAudio ? nil : "mono-audio-change"
        case .leftForeground: terms.isCheck ? "app-left" : nil
        case .interruptionBegan: "interruption"
        case .interruptionEnded: nil
        case .engineConfiguration: "engine-configuration"
        case .mediaServicesReset: "media-reset"
        }
    }
}

/// The circumstances of a hearing check, which also hold for the night after it. A change of them can
/// silence the sound.
struct SoundTerms: Equatable, Sendable {
    var outputs: Set<Output>
    /// 0...1. A check stops at any other volume, a night only above this one.
    var volume: Float
    /// The accessibility setting. It changes how the channels are put together.
    var isMonoAudio: Bool
    /// A check also stops when the app leaves the front.
    var isCheck: Bool
}

/// The answer to a hearing check. Only kept in memory.
struct CheckResult: Equatable, Sendable {
    /// The level at which the tone was heard, in dBFS, with all channels added up.
    var level: Double
    var terms: SoundTerms
    /// On the clock that never jumps.
    var time: TimeInterval
}

/// The phone, as the night needs it. Tests use a fake.
@MainActor
protocol NightHardware: AnyObject {
    var microphonePermission: MicrophonePermission { get }
    func askForMicrophone() async
    var isInForeground: Bool { get }
    var outputs: Set<Output> { get }
    /// 0...1.
    var outputVolume: Float { get }
    var isMonoAudio: Bool { get }
    var isOtherAudioPlaying: Bool { get }
    /// What iOS really gives, in seconds.
    var bufferDuration: Double { get }
    /// Whether iOS refused the last request for short buffers.
    var isBufferRequestRefused: Bool { get }
    var inputTypes: [String] { get }
    var power: Power { get }
    /// Sets up the audio session, asks for short buffers and activates it.
    func activateSession() throws
    func deactivateSession()
    /// Starts a new recording in place of any old one. `onLevels` may be called on any thread.
    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws
    func stopRecording()
    var isRecordingEngineRunning: Bool { get }
    /// Watches the terms for the next sound from now on. A change that breaks them
    /// silences the sound without waiting for the main thread. If it comes before the sound starts,
    /// the sound never becomes audible. It is always reported through `onChange` too.
    func watch(_ terms: SoundTerms)
    /// Each comes after `watch`, and replaces any other sound.
    func startNight(_ noise: NoiseLevel, tone: NightToneLevel) throws
    func startTone() throws
    /// Plays one tone over the noise of the night. False, and no tone, once that is silenced.
    func playNightTone() -> Bool
    /// False once the tone of a check has ended or been silenced.
    var isToneSounding: Bool { get }
    /// Silences the tone and returns the level that was sounding, or nil if none was.
    func toneHeard() -> Double?
    /// Silences the noise or the tone at once and throws its player away.
    func stopSound()
    /// Asks iOS for a little time while no audio keeps the app awake.
    func keepAwake(_ on: Bool)
    var onChange: (@MainActor (AudioChange) -> Void)? { get set }
}

/// Runs one hearing check or one night at a time. Only taps start them: `startCheck` and `start`.
@MainActor
@Observable
final class NightController {
    static let longestNight = 12.0 * 3600
    /// No levels for this long means that the recording is lost.
    static let silenceLimit = 3.0
    /// Nothing but digital silence for this long means the same.
    static let longestDigitalSilence = 10.0
    static let retryInterval = 5.0
    static let powerInterval = 300.0
    static let longestCheckAge = 3600.0
    static let tonesPerNight = 60
    static let toneInterval = 10.0
    /// A tone that is later than this is left out.
    static let toneTolerance = 1.0

    enum NoiseState: Equatable { case off, playing, silenced(cause: String) }

    /// What is on disk, as the screen shows it.
    struct SavedLine: Equatable {
        var text: String
        var isWarning = false
    }
    /// Nothing new on disk for this long is a warning.
    static let longestSavingGap = 15.0
    /// The button that begins a night.
    static let startTitle = "Start the night"

    /// Whether a night runs.
    private(set) var isRunning = false
    private(set) var isChecking = false
    /// The answer that the next night may use. Never stored.
    private(set) var checkResult: CheckResult?
    private(set) var noise = NoiseState.off
    /// Whether levels arrive, and not only digital silence.
    private(set) var isRecording = false
    /// Whether tonight's file can't be written.
    private(set) var writingFails = false
    /// How many ended nights still have lines that are not in their file.
    private(set) var unsavedNights = 0
    private(set) var tonesPlayed = 0
    private(set) var outputTypes: [String] = []
    /// Why the last start did nothing, or how the check or the night ended.
    private(set) var message: String?
    private(set) var saved = SavedLine(text: "")
    private static let checkDone =
        "Check done. It is good for one night, started within 60 minutes."
    /// After a completed check, which is easily taken for the start of the night. Not once a start was
    /// refused: then the message says what to do.
    var nextStep: String? {
        guard !isRunning, !isChecking, checkResult != nil, message == Self.checkDone else {
            return nil
        }
        return "No night runs yet. \"\(Self.startTitle)\" below begins it."
    }

    @ObservationIgnored private let reader: NightReader
    @ObservationIgnored private var isLooking = false
    @ObservationIgnored private var savedRows = SavedRows()
    /// When the rows on disk last changed, on the clock that never jumps.
    @ObservationIgnored private var rowsChangedAt = 0.0
    @ObservationIgnored private var nightsOnDisk: Int?
    @ObservationIgnored private(set) var file: NightFile?
    @ObservationIgnored private let hardware: any NightHardware
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let flushInterval: Double
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: () -> Calendar
    @ObservationIgnored private let uptime: @Sendable () -> TimeInterval
    /// Counts the starts, so that a report about an old file isn't taken for one about tonight's.
    @ObservationIgnored private var nightNumber = 0
    @ObservationIgnored private var waitsForRecording = false
    @ObservationIgnored private var startedAt = 0.0
    @ObservationIgnored private var terms = SoundTerms(
        outputs: [], volume: 0, isMonoAudio: false, isCheck: false)
    @ObservationIgnored private var toneLevel: NightToneLevel?
    /// When the first tone is due, on the clock that never jumps.
    @ObservationIgnored private var firstToneAt = 0.0
    @ObservationIgnored private var nextTone = 0
    @ObservationIgnored private var lastOutputs: Set<Output> = []
    @ObservationIgnored private var lastVolume: Float = 0
    @ObservationIgnored private var lastMonoAudio = false
    @ObservationIgnored private var lastOtherAudio = false
    @ObservationIgnored private var lastPower: Power?
    @ObservationIgnored private var lastPowerAt = 0.0
    @ObservationIgnored private var lastAttempt = 0.0
    @ObservationIgnored private var arrivals = Arrivals()
    /// After a loss or a retry, only a level above digital silence shows that the microphone works.
    @ObservationIgnored private var needsSound = false
    @ObservationIgnored private var lastBuffers = ""

    /// Starts nothing. `uptime` is a clock that never jumps, for every interval.
    init(
        hardware: any NightHardware, folder: URL, flushInterval: Double = NightFile.flushInterval,
        now: @escaping () -> Date = Date.init,
        calendar: @escaping () -> Calendar = { .current },
        uptime: @escaping @Sendable () -> TimeInterval = {
            Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9
        }
    ) {
        self.hardware = hardware
        self.folder = folder
        reader = NightReader(folder: folder)
        self.flushInterval = flushInterval
        self.now = now
        self.calendar = calendar
        self.uptime = uptime
        showOutputs()
        hardware.onChange = { [weak self] change in self?.handle(change) }
        showSaved()
        lookAtDisk()
    }

    // MARK: Taps

    /// Starts a night, or starts nothing at all and says why.
    func start(noiseLevel: Double, toneTime: ToneTime = .oneInTheMorning) async {
        guard !isRunning, !isChecking, await mayUseMicrophone(), hardware.isInForeground else {
            return
        }
        guard let level = NoiseLevel(noiseLevel) else {
            message = "That noise level is not allowed."
            return
        }
        guard let check = checkResult, uptime() - check.time <= Self.longestCheckAge else {
            checkResult = nil
            message = "Do a new hearing check first."
            return
        }
        guard let tone = NightToneLevel(check: check.level, outputs: check.terms.outputs) else {
            return
        }
        // One moment, on the clock that never jumps. Nothing that happens to the wall clock moves it.
        let time = now()
        guard let firstTone = toneTime.next(after: time, calendar: calendar()) else {
            message = "The time of the tones must be 1 minute to 11 hours ahead."
            return
        }
        firstToneAt = uptime() + firstTone.timeIntervalSince(time)
        begin(level, tone: tone, check: check)
    }

    /// Ends the night.
    func end() { end(cause: "tap") }

    /// Starts a hearing check, in place of any that is running, and throws the last result away.
    func startCheck() async {
        guard !isRunning else { return }
        if isChecking { endCheck(message: nil) }
        checkResult = nil
        guard await mayUseMicrophone(), !isRunning, !isChecking, hardware.isInForeground else {
            return
        }
        guard !hardware.isOtherAudioPlaying else {
            message = "Another app is playing. Stop it, then start the check."
            return
        }
        do {
            // The same set-up as the night, in the same order. The levels are thrown away.
            try hardware.activateSession()
            terms = SoundTerms(
                outputs: hardware.outputs, volume: hardware.outputVolume,
                isMonoAudio: hardware.isMonoAudio, isCheck: true)
            hardware.watch(terms)
            // A change after the reading but before the watch would have no other witness.
            if let cause = brokenTerm() {
                endCheck(message: Self.cancelled(cause))
                return
            }
            try hardware.startRecording { _ in }
            try hardware.startTone()
        } catch {
            stopAudio()
            message = "The audio could not start."
            return
        }
        isChecking = true
        message = nil
        // The outputs may have changed while the audio started.
        handle(.route(hardware.outputs))
    }

    /// "I hear it": ends the check with the level that was sounding.
    func heard() {
        guard isChecking else { return }
        let level = hardware.toneHeard()
        // A change that is not reported yet counts too.
        let cause = checkProblem()
        guard let level, cause == nil else {
            endCheck(message: cause ?? "The check had already ended. Start a new one.")
            return
        }
        checkResult = CheckResult(level: level, terms: terms, time: uptime())
        endCheck(message: Self.checkDone)
    }

    func cancelCheck() {
        guard isChecking else { return }
        endCheck(message: "Check cancelled.")
    }

    /// False if nothing may start yet. The question for permission never leads to a start by itself.
    private func mayUseMicrophone() async -> Bool {
        switch hardware.microphonePermission {
        case .granted: return true
        case .denied: message = "No microphone permission. Allow it in Settings, then tap again."
        case .notAsked:
            await hardware.askForMicrophone()
            message =
                hardware.microphonePermission == .granted
                ? "Microphone allowed. Tap again." : "Nothing starts without the microphone."
        }
        return false
    }

    // MARK: The hearing check

    /// What must end the check without waiting for a report, or nil.
    private func checkProblem() -> String? {
        if hardware.isOtherAudioPlaying { return Self.cancelled("other-audio") }
        return brokenTerm().map(Self.cancelled)
    }

    /// Asks the phone whether the terms still hold. Returns the cause if one doesn't.
    private func brokenTerm() -> String? {
        let readings: [AudioChange] = [
            .route(hardware.outputs), .volume(hardware.outputVolume),
            .monoAudio(hardware.isMonoAudio),
        ]
        return readings.lazy.compactMap { [terms] in $0.stopCause(under: terms) }.first
    }

    private static func cancelled(_ cause: String) -> String {
        "The check was cancelled (\(cause)). Start a new one."
    }

    private func endCheck(message: String?) {
        stopAudio()
        isChecking = false
        self.message = message
        showOutputs()
    }

    private func stopAudio() {
        hardware.stopSound()
        hardware.stopRecording()
        hardware.deactivateSession()
    }

    // MARK: The night

    private func begin(_ level: NoiseLevel, tone: NightToneLevel, check: CheckResult) {
        do {
            try hardware.activateSession()
        } catch {
            stopAudio()
            message = "The audio could not start."
            return
        }
        // Compared once the session is active, because only then the outputs are the real ones.
        terms = check.terms
        terms.isCheck = false
        hardware.watch(terms)
        if let cause = brokenTerm() {
            stopAudio()
            message =
                "Something has changed since the check (\(cause)). Do a new hearing check first."
            return
        }
        let time = now()
        nightNumber += 1
        let file = NightFile(folder: folder, start: time, flushInterval: flushInterval) {
            [weak self, nightNumber] fails in
            DispatchQueue.main.async { self?.writingReport(fails: fails, night: nightNumber) }
        }
        self.file = file
        startedAt = uptime()
        do {
            lastOutputs = terms.outputs
            lastVolume = hardware.outputVolume
            lastMonoAudio = terms.isMonoAudio
            lastOtherAudio = false
            toneLevel = tone
            nextTone = 0
            tonesPlayed = 0
            needsSound = false
            lastBuffers = ""
            // The recording comes first, so that its start can't disturb the noise.
            try startRecording()
            try hardware.startNight(level, tone: tone)
        } catch {
            stopAudio()
            self.file = nil
            message = "The audio could not start."
            return
        }
        isRunning = true
        checkResult = nil
        isRecording = false
        noise = .playing
        message = nil
        writingFails = false
        savedRows = SavedRows()
        rowsChangedAt = startedAt
        showSaved()
        let levels = String(
            format: "noise=%.1f check=%.1f tone=%.1f volume=%.2f check-volume=%.2f",
            locale: Self.plain, level.dBFS, check.level, tone.dBFS, lastVolume, terms.volume)
        let wait = Int((firstToneAt - uptime()).rounded())
        log(
            "start \(levels) tones-in=\(wait) mono=\(terms.isMonoAudio)"
                + " output=\(types(terms.outputs))")
        lastPower = nil
        logPowerIfDue()
        // They may have changed while the audio started.
        askThePhone()
        lookAtDisk()
    }

    private func end(cause: String) {
        guard isRunning else { return }
        isRunning = false
        // Without audio iOS may suspend the app at any moment, so ask for time first.
        waitsForRecording = false
        unsavedNights += 1
        updateAwake()
        stopAudio()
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
        nightsOnDisk = nil
        showSaved()
        lookAtDisk()
    }

    /// Called every second while the app runs. Outside a check or a night it only looks at the disk.
    func tick() {
        showSaved()
        lookAtDisk()
        if isChecking {
            if let problem = checkProblem() {
                endCheck(message: problem)
            } else if !hardware.isToneSounding {
                endCheck(message: "Nobody tapped, so the check has ended. Start a new one.")
            }
            return
        }
        guard isRunning else { return }
        guard uptime() - startedAt < Self.longestNight else {
            end(cause: "12-hours")
            return
        }
        if isMicrophoneWorking {
            needsSound = false
            if !isRecording {
                isRecording = true
                waitsForRecording = false
                updateAwake()
                log("recording on input=\(hardware.inputTypes.joined(separator: "+"))")
            }
        } else {
            recordingLost(isSilent: arrivals.digitalSilence >= Self.longestDigitalSilence)
            if uptime() - lastAttempt >= Self.retryInterval { restartRecording() }
        }
        askThePhone()
        playDueTone()
        logPowerIfDue()
        file?.flushIfDue()
    }

    /// Asks for what events may not report, or not in time.
    private func askThePhone() {
        handle(.volume(hardware.outputVolume), by: "asking")
        handle(.monoAudio(hardware.isMonoAudio), by: "asking")
        if let cause = brokenTerm() { silence(cause: cause) }
        let otherAudio = hardware.isOtherAudioPlaying
        if otherAudio != lastOtherAudio {
            lastOtherAudio = otherAudio
            log("other-audio \(otherAudio ? "on" : "off")")
        }
        let duration = String(format: "%.2f", locale: Self.plain, hardware.bufferDuration * 1000)
        let request = hardware.isBufferRequestRefused ? "refused" : "accepted"
        let buffers = "buffer ms=\(duration) request=\(request)"
        if buffers != lastBuffers {
            lastBuffers = buffers
            log(buffers)
        }
    }

    /// Plays the tone that is due now, if any. Called several times a second. Each tone gets one chance,
    /// and none is made up for later.
    func playDueTone() {
        guard isRunning, noise == .playing else { return }
        while nextTone < Self.tonesPerNight {
            let late = uptime() - firstToneAt - Double(nextTone) * Self.toneInterval
            guard late >= 0 else { return }
            nextTone += 1
            if late > Self.toneTolerance {
                log("tone left-out cause=late")
            } else if isMicrophoneWorking, let latest = arrivals.latest,
                uptime() - latest <= Self.toneTolerance
            {
                guard hardware.playNightTone(), let toneLevel else { return }
                tonesPlayed += 1
                log("tone level=" + String(format: "%.1f", locale: Self.plain, toneLevel.dBFS))
            } else {
                log("tone left-out cause=no-levels")
            }
        }
    }

    /// Handles what the phone reports. Silencing always comes before anything else.
    /// `source` is for the file.
    func handle(_ change: AudioChange, by source: String = "event") {
        if isChecking {
            if let cause = change.stopCause(under: terms) {
                endCheck(message: Self.cancelled(cause))
            }
            return
        }
        guard isRunning else {
            showOutputs()
            return
        }
        if let cause = change.stopCause(under: terms) { silence(cause: cause) }
        switch change {
        case .route(let outputs, let reason, let before):
            log("route reason=\(reason) before=\(types(before)) after=\(types(outputs))")
            guard outputs != lastOutputs else { return }
            lastOutputs = outputs
            showOutputs()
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
        case .volume(let volume):
            guard volume != lastVolume else { return }
            lastVolume = volume
            log("volume now=\(String(format: "%.2f", locale: Self.plain, volume)) by=\(source)")
        case .monoAudio(let isOn):
            guard isOn != lastMonoAudio else { return }
            if let isOn { lastMonoAudio = isOn }
            log("mono-audio now=\(isOn.map(String.init) ?? "unread") by=\(source)")
        case .leftForeground:
            break
        }
    }

    /// Silences the noise and the tones until a person taps Start for a new night.
    private func silence(cause: String) {
        guard noise == .playing else { return }
        hardware.stopSound()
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
            arrivals.note(levels, at: uptime())
            file?.add(levels)
        }
    }

    private func restartRecording() {
        recordingLost()
        needsSound = true
        // Also if the recording had not come back yet: what arrived before this attempt is no sign.
        arrivals = Arrivals()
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

    /// The one rule for the state of the recording and for the tones.
    private var isMicrophoneWorking: Bool {
        guard let latest = arrivals.latest, uptime() - latest < Self.silenceLimit,
            arrivals.digitalSilence < Self.longestDigitalSilence
        else { return false }
        return arrivals.hasSound || !needsSound
    }

    private func recordingLost(isSilent: Bool = false) {
        guard isRecording else { return }
        needsSound = true
        // Levels from before the loss don't count as a sign that the recording is back.
        arrivals = Arrivals()
        isRecording = false
        waitForRecording()
        log(isSilent ? "recording off cause=silence" : "recording off")
    }

    private func waitForRecording() {
        waitsForRecording = true
        updateAwake()
    }

    /// Asks again each time, because the time iOS gave before may have run out.
    private func updateAwake() { hardware.keepAwake(waitsForRecording || unsavedNights > 0) }

    // MARK: Log and screen

    private func log(_ event: String) { file?.add(event, at: now()) }

    private static let plain = Locale(identifier: "en_US_POSIX")

    /// Port types only. Names and UIDs never reach the file.
    private func types(_ outputs: Set<Output>) -> String { types(outputs.map(\.type)) }

    private func types(_ types: [String]) -> String {
        types.isEmpty ? "none" : types.sorted().joined(separator: "+")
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
        lookAtDisk()
    }

    // MARK: What is on disk

    /// One look at a time, so that a slow disk can't pile them up.
    func lookAtDisk() {
        guard !isLooking else { return }
        isLooking = true
        reader.look(at: isRunning ? file?.url : nil) { [weak self, nightNumber] found in
            DispatchQueue.main.async { self?.show(found, night: nightNumber) }
        }
    }

    private func show(_ found: NightReader.Found, night: Int) {
        isLooking = false
        switch found {
        case .rows(let rows) where isRunning && night == nightNumber:
            if rows != savedRows { rowsChangedAt = uptime() }
            savedRows = rows
        case .nights(let count) where !isRunning:
            nightsOnDisk = count
        default:
            // A night began or ended meanwhile.
            lookAtDisk()
        }
        showSaved()
    }

    private func showSaved() {
        let line = isRunning ? tonightLine : SavedLine(text: nightsText)
        if saved != line { saved = line }
    }

    private var nightsText: String {
        "Nights saved on this iPhone: \(nightsOnDisk.map(String.init) ?? "unknown")"
    }

    /// The age is that of the last row on disk. If the clock on the wall was set back, it is at least the
    /// time since the last change.
    private var tonightLine: SavedLine {
        let unchanged = uptime() - rowsChangedAt
        guard let last = savedRows.last else {
            return SavedLine(
                text: "Saved: \(savedRows.count) rows",
                isWarning: unchanged >= Self.longestSavingGap)
        }
        let age = max(unchanged, now().timeIntervalSince(last))
        return SavedLine(
            text: "Saved: \(savedRows.count) rows, last one \(Int(age)) s ago",
            isWarning: age >= Self.longestSavingGap)
    }
}

/// When the levels of one recording arrived, on the `uptime` clock, and whether they were only digital
/// silence.
private final class Arrivals: Sendable {
    private struct State {
        var latest: TimeInterval?
        /// The first of the levels that have been digital silence without a break until now.
        var silentSince: TimeInterval?
        var hasSound = false
    }

    private let state = Mutex(State())

    var latest: TimeInterval? { state.withLock { $0.latest } }
    /// Whether any level was above digital silence.
    var hasSound: Bool { state.withLock { $0.hasSound } }
    /// For how long every level has been digital silence, in seconds.
    var digitalSilence: TimeInterval {
        state.withLock {
            guard let latest = $0.latest, let since = $0.silentSince else { return 0 }
            return latest - since
        }
    }

    func note(_ levels: [Level], at uptime: TimeInterval) {
        guard !levels.isEmpty else { return }
        state.withLock {
            $0.latest = uptime
            for level in levels {
                if level.dBFS > Level.digitalSilence {
                    $0.hasSound = true
                    $0.silentSince = nil
                } else if $0.silentSince == nil {
                    $0.silentSince = uptime
                }
            }
        }
    }
}
