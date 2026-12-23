import AVFoundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// What needs the inside of `PhoneAudio`. On the simulator, and only digital silence reaches an output.
@Suite(.serialized) struct PhoneAudioUnitTests {
    private let center = NotificationCenter()
    private let phone: PhoneAudio
    private let notices = Notices()

    private final class Notices: Sendable {
        private let all = Mutex<[AudioNotice]>([])
        func add(_ notice: AudioNotice) { all.withLock { $0.append(notice) } }
        var halts: Int { all.withLock { $0.filter { $0 == .engineHalted }.count } }
    }

    init() {
        phone = PhoneAudio(notifications: center)
        phone.observe { [notices] in notices.add($0) }
    }

    private func playSilence(on phone: PhoneAudio) throws {
        _ = try phone.activate(.study)
        try phone.play { $0.update(repeating: 0) }
    }

    private func reportChange(of engine: AVAudioEngine?) {
        center.post(name: .AVAudioEngineConfigurationChange, object: engine)
    }

    /// Rendered offline, through the same connection as on the phone.
    @Test(arguments: [1, 2, 4, 6] as [AVAudioChannelCount])
    func channelsShareTheLevel(channels: AVAudioChannelCount) throws {
        let rate = 48_000.0
        let frames: AVAudioFrameCount = 480
        let engine = AVAudioEngine()
        let layout = try #require(
            AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channels))
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: layout)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: frames)
        let wave = (0..<Int(frames)).map { 0.8 * Float(sin(Double($0) * 0.1)) }
        let source = try PhoneAudio.connect(
            { output in
                for frame in output.indices { output[frame] = wave[frame] }
            }, to: engine, sampleRate: rate, channels: channels)
        try engine.start()
        let buffer = try #require(
            AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: frames))
        #expect(try engine.renderOffline(frames, to: buffer) == .success)
        engine.stop()
        engine.detach(source)

        let data = try #require(buffer.floatChannelData)
        #expect(buffer.format.channelCount == channels)
        for frame in 0..<Int(frames) {
            let parts = (0..<Int(channels)).map { data[$0][frame] }
            #expect(abs(parts.reduce(0, +) - wave[frame]) < 1e-5)
            #expect(parts.allSatisfy { abs($0 - parts[0]) < 1e-6 })
        }
    }

    @Test func onlyThePlayingEngineReportsItsHalt() throws {
        reportChange(of: AVAudioEngine())
        reportChange(of: nil)
        #expect(notices.halts == 0)
        try playSilence(on: phone)
        defer {
            phone.halt()
            phone.deactivate()
        }
        reportChange(of: AVAudioEngine())
        reportChange(of: nil)
        #expect(notices.halts == 0)
        reportChange(of: phone.engine)
        #expect(notices.halts == 1)
    }

    /// Not at once, and not late, while the next engine plays.
    @Test func aHaltOnPurposeIsNeverReported() throws {
        try playSilence(on: phone)
        let old = try #require(phone.engine)
        phone.halt()
        reportChange(of: old)
        #expect(notices.halts == 0)
        try playSilence(on: phone)
        defer {
            phone.halt()
            phone.deactivate()
        }
        #expect(phone.engine !== old)
        reportChange(of: old)
        #expect(notices.halts == 0)
    }

    /// The same with whatever iOS itself reports about a start and a halt.
    @Test func startsAndHaltsBringNoHaltFromTheSystem() async throws {
        let phone = PhoneAudio()
        phone.observe { [notices] in notices.add($0) }
        for _ in 0..<5 {
            try playSilence(on: phone)
            try await Task.sleep(for: .milliseconds(100))
            phone.halt()
        }
        phone.deactivate()
        try await Task.sleep(for: .milliseconds(500))
        #expect(notices.halts == 0)
    }

    /// Freed inside its own notice, an engine can deadlock.
    @Test func anEngineOutlivesItsNotice() async throws {
        try playSilence(on: phone)
        weak let engine = phone.engine
        phone.observe { [weak phone] _ in phone?.halt() }
        autoreleasepool { reportChange(of: phone.engine) }
        #expect(phone.engine == nil)
        #expect(engine != nil, "kept until the notice is surely over")
        phone.deactivate()
        for _ in 0..<100 where engine != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(engine == nil, "but not forever")
    }

    @Test func withoutASessionNothingPlays() {
        #expect(throws: PhoneAudioError.self) { try phone.play { $0.update(repeating: 0) } }
        #expect(phone.engine == nil)
    }
}
