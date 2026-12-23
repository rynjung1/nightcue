import AVFoundation
import Synchronization
import Testing

@testable import S2NightAudio

/// A clock that tests move by hand.
final class TestClock: Sendable {
    private let elapsed = Mutex(0.0)
    /// How far the clock on the wall was moved. `uptime` doesn't notice.
    private let moved = Mutex(0.0)
    var uptime: Double { elapsed.withLock { $0 } }
    /// Starts at 22:00 GMT, so 01:00 is 3 hours ahead.
    var now: Date {
        Date(timeIntervalSince1970: 1_029_600 + uptime + moved.withLock { $0 })
    }
    func moveWallClock(_ seconds: Double) { moved.withLock { $0 += seconds } }
    func advance(_ seconds: Double) { elapsed.withLock { $0 += seconds } }
}

@MainActor
final class FakeHardware: NightHardware {
    nonisolated static let speaker = Output(type: "Speaker", uid: "uid-of-the-speaker")
    nonisolated static let earbuds = Output(
        type: "BluetoothA2DPOutput", uid: "00:11:22:33:44:55-secret")

    var microphonePermission = MicrophonePermission.granted
    var permissionAfterAsking = MicrophonePermission.denied
    var isInForeground = true
    var outputs: Set<Output> = [FakeHardware.earbuds]
    var outputVolume: Float = 0.5
    var isMonoAudio = false
    var isOtherAudioPlaying = false
    var bufferDuration = 0.01
    var isBufferRequestRefused = false
    var inputTypes = ["MicrophoneBuiltIn"]
    var power = Power(battery: 0.8, isCharging: true, isLowPowerMode: false)
    var onChange: (@MainActor (AudioChange) -> Void)?

    var activationFails = false
    var recordingFails = false
    var isRecordingEngineRunning = false
    var isNoisePlaying = false
    var noiseStarts: [NoiseLevel] = []
    var nightToneLevels: [NightToneLevel] = []
    /// When each tone of the night was played, on the clock that never jumps.
    var nightTones: [Double] = []
    var toneStarts = 0
    /// The level that the fake tone has, while no `player` is set.
    var toneLevel = -50.0
    private var toneSounds = false
    var recordingAttempts: [Double] = []
    var sessionActivations = 0
    /// Tests set it to false when the time iOS gives runs out.
    var isKeptAwake = false
    var isSessionActive = false
    private var onLevels: (@Sendable ([Level]) -> Void)?
    /// Set to render what a check or a night would play.
    var player: SoundPlayer?
    let clock: TestClock

    init(clock: TestClock) { self.clock = clock }

    func askForMicrophone() async { microphonePermission = permissionAfterAsking }
    func activateSession() throws {
        sessionActivations += 1
        if activationFails { throw AudioFailure.noOutput }
        isSessionActive = true
    }
    func deactivateSession() { isSessionActive = false }
    func startRecording(onLevels: @escaping @Sendable ([Level]) -> Void) throws {
        recordingAttempts.append(clock.uptime)
        if recordingFails { throw AudioFailure.noInput }
        isRecordingEngineRunning = true
        self.onLevels = onLevels
    }
    func stopRecording() {
        isRecordingEngineRunning = false
        onLevels = nil
    }
    func watch(_ terms: SoundTerms) {}
    func startTone() throws {
        toneStarts += 1
        toneSounds = true
    }
    var isToneSounding: Bool {
        guard let player else { return toneSounds }
        return !player.renderer.isSilenced
    }
    func toneHeard() -> Double? {
        if let player { return (player.renderer as? ToneRenderer)?.heard(delay: 0) }
        defer { toneSounds = false }
        return toneSounds ? toneLevel : nil
    }
    /// The tone ends by itself.
    func endTone() { toneSounds = false }
    func startNight(_ noise: NoiseLevel, tone: NightToneLevel) throws {
        noiseStarts.append(noise)
        nightToneLevels.append(tone)
        nightTones = []
        isNoisePlaying = true
    }
    func playNightTone() -> Bool {
        guard isNoisePlaying else { return false }
        nightTones.append(clock.uptime)
        return (player?.renderer as? NightRenderer)?.playTone() ?? true
    }
    func stopSound() {
        isNoisePlaying = false
        toneSounds = false
        player?.renderer.silence()
    }
    func keepAwake(_ on: Bool) { isKeptAwake = on }

    func notifyRoute() { onChange?(.route(outputs)) }

    func deliverLevel(_ dBFS: Double = -50) { onLevels?([Level(start: clock.now, dBFS: dBFS)]) }
}

/// A controller on a fake phone, with a folder of its own.
@MainActor
final class Night {
    static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    let clock = TestClock()
    let hardware: FakeHardware
    let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
    let controller: NightController

    init() {
        hardware = FakeHardware(clock: clock)
        controller = NightController(
            hardware: hardware, folder: folder, flushInterval: 0.2, now: { [clock] in clock.now },
            calendar: { Self.calendar },
            uptime: { [clock] in clock.uptime })
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    /// A hearing check, a tap on Start, and two seconds.
    func start(_ level: Double = -40) async {
        await begin(level)
        run(seconds: 2)
    }

    func begin(_ level: Double = -40) async {
        await check()
        await controller.start(noiseLevel: level)
    }

    /// A hearing check that is answered. Its traces in the fake are wiped, so that tests see only what
    /// the night does.
    func check() async {
        guard !controller.isRunning else { return }
        await controller.startCheck()
        controller.heard()
        hardware.sessionActivations = 0
        hardware.recordingAttempts = []
    }

    /// Lets time pass as on the phone: a tick each second, and levels while the recording runs.
    func run(seconds: Int, level: Double = -50) {
        for _ in 0..<seconds {
            clock.advance(1)
            hardware.deliverLevel(level)
            controller.tick()
        }
    }

    /// Everything on disk, once the waiting writes are done.
    func text(_ file: NightFile?) -> String {
        file?.queue.sync {}
        guard let file else { return "" }
        return (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
    }

    var filesExist: Bool {
        let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path)
        return !(names ?? []).isEmpty
    }
}

/// Returns once everything that was sent to the main queue before has run.
@MainActor
func settle() async {
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
}

/// Renders a player without a phone: `frames` frames with all output channels added up.
@MainActor
func renderSum(_ player: SoundPlayer, frames: Int) throws -> [Float] {
    let channels = try renderChannels(player, frames: frames)
    guard var sum = channels.first else { return [] }
    for channel in channels.dropFirst() {
        for frame in sum.indices { sum[frame] += channel[frame] }
    }
    return sum
}

/// The peak of each 10 ms, in dBFS. For the tone these are five whole periods.
func levels(_ samples: [Float], rate: Double) -> [Double] {
    let window = Int(rate) / 100
    return stride(from: 0, to: samples.count - window + 1, by: window).map { start in
        let peak = samples[start..<(start + window)].map(abs).max() ?? 0
        return peak > 0 ? 20 * log10(Double(peak)) : -160
    }
}

/// Renders a player without a phone: `frames` frames of each output channel.
@MainActor
func renderChannels(_ player: SoundPlayer, frames: Int) throws -> [[Float]] {
    let engine = player.engine
    let format = engine.manualRenderingFormat
    var channels = [[Float]](repeating: [], count: Int(format.channelCount))
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256) else { return [] }
    var done = 0
    while done < frames {
        let count = AVAudioFrameCount(min(256, frames - done))
        guard try engine.renderOffline(count, to: buffer) == .success,
            let data = buffer.floatChannelData
        else { break }
        for channel in channels.indices {
            channels[channel] += UnsafeBufferPointer(
                start: data[channel], count: Int(buffer.frameLength))
        }
        done += Int(buffer.frameLength)
    }
    return channels
}

/// The same, with each frame from its louder channel.
@MainActor
func render(_ player: SoundPlayer, frames: Int) throws -> [Float] {
    let channels = try renderChannels(player, frames: frames)
    guard var loudest = channels.first else { return [] }
    for channel in channels.dropFirst() {
        for frame in loudest.indices where abs(channel[frame]) > abs(loudest[frame]) {
            loudest[frame] = channel[frame]
        }
    }
    return loudest
}

@MainActor
func offlinePlayer(
    _ level: NoiseLevel, tone: Double = -50, sampleRate: Double, channels: AVAudioChannelCount = 2
) throws -> SoundPlayer {
    let player = try SoundPlayer.night(
        level, tone: try #require(NightToneLevel(check: tone, outputs: [FakeHardware.speaker])),
        engine: try offlineEngine(sampleRate: sampleRate, channels: channels))
    try player.start()
    return player
}

@MainActor
func offlineTone(sampleRate: Double = 48_000, channels: AVAudioChannelCount = 2) throws
    -> SoundPlayer
{
    let player = try SoundPlayer.tone(
        engine: try offlineEngine(sampleRate: sampleRate, channels: channels))
    try player.start()
    return player
}

@MainActor
func offlineEngine(sampleRate: Double, channels: AVAudioChannelCount) throws
    -> AVAudioEngine
{
    let engine = AVAudioEngine()
    let layout = try #require(
        AVAudioChannelLayout(
            layoutTag: channels == 1
                ? kAudioChannelLayoutTag_Mono
                : channels == 2
                    ? kAudioChannelLayoutTag_Stereo : kAudioChannelLayoutTag_Quadraphonic
        ))
    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channelLayout: layout)
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 256)
    return engine
}
