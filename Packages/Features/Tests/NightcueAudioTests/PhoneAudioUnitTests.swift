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
        var halts: Int { all.withLock { $0.filter { $0 == .engineHalted(7) }.count } }
        /// Those since the last call.
        func take() -> [AudioNotice] {
            all.withLock { all in
                defer { all = [] }
                return all
            }
        }
    }

    init() {
        phone = PhoneAudio(notifications: center)
        phone.observe { [notices] in notices.add($0) }
    }

    private func playSilence(on phone: PhoneAudio) throws {
        _ = try phone.activate(.study)
        try phone.play(7) { $0.update(repeating: 0) }
    }

    private func reportChange(of engine: AVAudioEngine?) {
        center.post(name: .AVAudioEngineConfigurationChange, object: engine)
    }

    /// Nothing is changed, and nobody is asked.
    @Test(arguments: [MicrophonePermission.notAsked, .denied])
    func aCheckWithoutPermissionTouchesNothing(permission: MicrophonePermission) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.ambient)
        let before = PhoneAudio.microphonePermission()
        let phone = PhoneAudio(notifications: NotificationCenter(), permission: { permission })
        #expect(throws: HearingCheckRefusal.microphoneNotAllowed) {
            try phone.activate(.hearingCheck)
        }
        #expect(session.category == .ambient)
        #expect(PhoneAudio.microphonePermission() == before)
    }

    /// Only this one reason says that an output is gone. Any other, and none, is still a change.
    @Test func theReasonOfARouteChangeIsRead() {
        func post(_ info: [AnyHashable: Any]?) -> [AudioNotice] {
            center.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: info)
            return notices.take()
        }
        let key = AVAudioSessionRouteChangeReasonKey
        let gone = AVAudioSession.RouteChangeReason.oldDeviceUnavailable
        #expect(post([key: gone.rawValue]) == [.outputIsGone])
        // As iOS sends it.
        #expect(post([key: NSNumber(value: gone.rawValue)]) == [.outputIsGone])
        let others: [AVAudioSession.RouteChangeReason] = [
            .unknown, .newDeviceAvailable, .categoryChange, .override, .wakeFromSleep,
            .noSuitableRouteForCategory, .routeConfigurationChange,
        ]
        for reason in others { #expect(post([key: reason.rawValue]) == [.outputsMayHaveChanged]) }
        for info in [nil, [:], [key: "2"], [key: UInt(99)]] as [[AnyHashable: Any]?] {
            #expect(post(info) == [.outputsMayHaveChanged])
        }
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
        #expect(throws: PhoneAudioError.self) { try phone.play(7) { $0.update(repeating: 0) } }
        #expect(phone.engine == nil)
    }

    /// iOS may already be reporting on an engine that never got its sound.
    @Test func anEngineThatIsNotConnectedIsKeptForAMoment() async throws {
        let kept = WeakEngine()
        let phone = PhoneAudio(notifications: center) { _, engine, _, _ in
            kept.engine = engine
            throw PhoneAudioError.noOutput
        }
        autoreleasepool {
            _ = #expect(throws: PhoneAudioError.self) { try playSilence(on: phone) }
        }
        #expect(kept.engine != nil, "kept until a notice is surely over")
        #expect(phone.engine == nil)
        phone.deactivate()
        for _ in 0..<100 where kept.engine != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(kept.engine == nil, "but not forever")
    }

    /// `@unchecked Sendable`: only the test's own calls touch it, one after another.
    private final class WeakEngine: @unchecked Sendable { weak var engine: AVAudioEngine? }

    enum Loss: CaseIterable { case headphonesGone, engineHalted, call }

    /// The owner on the real session and engine.
    @Test(arguments: Loss.allCases) func theOwnerPlaysOnThePhone(loss: Loss) async throws {
        let muted = MutedPhone(phone)
        let player = StudyLoop(owner: AudioOwner(hardware: muted))
        let sound = SignatureID(rawValue: "sig-01")
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
        #expect(muted.hasSounded)
        let engine = try #require(phone.engine)
        #expect(engine.isRunning)
        let (halts, deactivations) = (muted.halts, muted.deactivations)

        switch loss {
        case .headphonesGone:
            muted.present.withLock { $0 = [AudioOutput(type: "Speaker", id: "speaker")] }
            center.post(name: AVAudioSession.routeChangeNotification, object: nil)
        case .engineHalted: reportChange(of: engine)
        case .call:
            let type = AVAudioSession.InterruptionType.began.rawValue
            center.post(
                name: AVAudioSession.interruptionNotification, object: nil,
                userInfo: [AVAudioSessionInterruptionTypeKey: type])
        }
        #expect(await !player.isPlaying)
        // Until the engine has halted, the fade may still be rendered.
        for _ in 0..<200 where muted.halts == halts { try await Task.sleep(for: .milliseconds(5)) }
        #expect(muted.halts > halts)
        muted.forget()
        // Except after a call it now waits 2 s for other headphones, with a silent engine. In between there is
        // a moment without any engine, so only the session tells when that is over.
        var waitingEngine: AVAudioEngine?
        for _ in 0..<400 where muted.deactivations == deactivations {
            waitingEngine = waitingEngine ?? phone.engine
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(muted.deactivations > deactivations)
        #expect((waitingEngine != nil) == (loss != .call), "the wait has an engine of its own")
        #expect(waitingEngine !== engine)
        #expect(!muted.hasSounded)
        #expect(phone.engine == nil && !engine.isRunning && waitingEngine?.isRunning != true)

        muted.present.withLock { $0 = [MutedPhone.headphones] }
        muted.forget()
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
        #expect(muted.hasSounded)
        #expect(phone.engine !== engine)
        await player.stop()
        #expect(phone.engine == nil)
    }

    @Test func theLoopMovesOnThePhone() async throws {
        let muted = MutedPhone(phone)
        let player = StudyLoop(owner: AudioOwner(hardware: muted))
        try await player.start(signature: SignatureID(rawValue: "sig-01"), mode: .overMusic)
        let engine = try #require(phone.engine)
        muted.present.withLock { $0 = [AudioOutput(type: "Headphones", id: "others")] }
        let began = ContinuousClock.now
        center.post(name: AVAudioSession.routeChangeNotification, object: nil)
        reportChange(of: engine)
        #expect(await !player.isPlaying)
        for _ in 0..<200 {
            if await player.isPlaying { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(ContinuousClock.now - began < .seconds(2.3))
        #expect(await player.isPlaying)
        #expect(phone.engine !== engine && phone.engine?.isRunning == true)
        await player.stop()
        #expect(phone.engine == nil)
    }
}

/// The real session and engine, which report headphones. What the owner lets out is noted and then made
/// silent, so nothing can be heard.
private final class MutedPhone: AudioHardware {
    static let headphones = AudioOutput(type: "Headphones", id: "headphones")
    let present = Mutex<Set<AudioOutput>>([headphones])
    private let phone: PhoneAudio
    private let sounded = Atomic(false)
    private let haltCount = Atomic(0)
    private let deactivationCount = Atomic(0)

    init(_ phone: PhoneAudio) { self.phone = phone }

    /// Whether the owner let out anything but digital silence.
    var hasSounded: Bool { sounded.load(ordering: .acquiring) }
    func forget() { sounded.store(false, ordering: .releasing) }

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) { phone.observe(handler) }
    func outputs() -> Set<AudioOutput> { present.withLock { $0 } }
    func isOtherAudioPlaying() -> Bool { false }
    func activate(_ use: AudioUse) throws -> Double { try phone.activate(use) }
    func play(
        _ engine: Int, _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void
    ) throws {
        try phone.play(engine) { [self] output in
            render(output)
            if output.contains(where: { $0 != 0 }) { sounded.store(true, ordering: .releasing) }
            output.update(repeating: 0)
        }
    }
    /// Counted once the engine has stopped, so that nothing of it is rendered any more.
    func halt() {
        phone.halt()
        haltCount.add(1, ordering: .releasing)
    }
    var halts: Int { haltCount.load(ordering: .acquiring) }
    func deactivate() {
        phone.deactivate()
        deactivationCount.add(1, ordering: .releasing)
    }
    var deactivations: Int { deactivationCount.load(ordering: .acquiring) }
}
