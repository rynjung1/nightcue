import AVFoundation
import Synchronization
import Testing

@testable import S2NightAudio

/// A clock that tests move by hand.
final class TestClock: Sendable {
    private let elapsed = Mutex(0.0)
    var uptime: Double { elapsed.withLock { $0 } }
    var now: Date { Date(timeIntervalSince1970: 1_000_000 + uptime) }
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
    var inputTypes = ["MicrophoneBuiltIn"]
    var power = Power(battery: 0.8, isCharging: true, isLowPowerMode: false)
    var onChange: (@MainActor (AudioChange) -> Void)?

    var recordingFails = false
    var isRecordingEngineRunning = false
    var isNoisePlaying = false
    var noiseStarts: [NoiseLevel] = []
    var recordingAttempts: [Double] = []
    var sessionActivations = 0
    /// Tests set it to false when the time iOS gives runs out.
    var isKeptAwake = false
    var isSessionActive = false
    private var onLevels: (@Sendable ([Level]) -> Void)?
    /// Set to render what a night would play.
    var player: NoisePlayer?
    let clock: TestClock

    init(clock: TestClock) { self.clock = clock }

    func askForMicrophone() async { microphonePermission = permissionAfterAsking }
    func activateSession() throws {
        sessionActivations += 1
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
    func startNoise(_ level: NoiseLevel, on outputs: Set<Output>) throws {
        noiseStarts.append(level)
        isNoisePlaying = true
    }
    func stopNoise() {
        isNoisePlaying = false
        player?.silence()
    }
    func keepAwake(_ on: Bool) { isKeptAwake = on }

    func notifyRoute() { onChange?(.route(outputs)) }

    func deliverLevel(_ dBFS: Double = -50) { onLevels?([Level(start: clock.now, dBFS: dBFS)]) }
}

/// A controller on a fake phone, with a folder of its own.
@MainActor
final class Night {
    let clock = TestClock()
    let hardware: FakeHardware
    let folder = FileManager.default.temporaryDirectory.appending(path: "s2-\(UUID())/Nights")
    let controller: NightController

    init() {
        hardware = FakeHardware(clock: clock)
        controller = NightController(
            hardware: hardware, folder: folder, flushInterval: 0.2, now: { [clock] in clock.now },
            uptime: { [clock] in clock.uptime })
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    func start(_ level: Double = -40) async {
        await controller.start(noiseLevel: level)
        run(seconds: 2)
    }

    /// Lets time pass as on the phone: a tick each second, and levels while the recording runs.
    func run(seconds: Int) {
        for _ in 0..<seconds {
            clock.advance(1)
            hardware.deliverLevel()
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

/// Renders a player without a phone: `frames` frames of each output channel.
@MainActor
func renderChannels(_ player: NoisePlayer, frames: Int) throws -> [[Float]] {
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
func render(_ player: NoisePlayer, frames: Int) throws -> [Float] {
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
    _ level: NoiseLevel, sampleRate: Double, channels: AVAudioChannelCount = 2
) throws -> NoisePlayer {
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
    let player = try NoisePlayer(level: level, engine: engine)
    try player.start()
    return player
}
