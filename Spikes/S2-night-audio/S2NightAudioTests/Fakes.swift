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
    static let speaker = Output(type: "Speaker", uid: "uid-of-the-speaker")
    static let earbuds = Output(type: "BluetoothA2DPOutput", uid: "00:11:22:33:44:55-secret")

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
    func startNoise(_ level: NoiseLevel) throws {
        noiseStarts.append(level)
        isNoisePlaying = true
    }
    func stopNoise() {
        isNoisePlaying = false
        player?.silence()
    }
    func keepAwake(_ on: Bool) { isKeptAwake = on }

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
            hardware: hardware, folder: folder, now: { [clock] in clock.now },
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

/// Renders a player without a phone: `frames` frames, each from its louder channel.
@MainActor
func render(_ player: NoisePlayer, frames: Int) throws -> [Float] {
    let engine = player.engine
    let format = engine.manualRenderingFormat
    var samples: [Float] = []
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256) else { return [] }
    while samples.count < frames {
        let count = AVAudioFrameCount(min(256, frames - samples.count))
        guard try engine.renderOffline(count, to: buffer) == .success,
            let data = buffer.floatChannelData
        else { break }
        for frame in 0..<Int(buffer.frameLength) {
            let left = data[0][frame]
            let right = data[Int(format.channelCount) - 1][frame]
            samples.append(abs(left) > abs(right) ? left : right)
        }
    }
    return samples
}

@MainActor
func offlinePlayer(_ level: NoiseLevel, sampleRate: Double) throws -> NoisePlayer {
    let engine = AVAudioEngine()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 256)
    let player = try NoisePlayer(level: level, engine: engine)
    try player.start()
    return player
}
