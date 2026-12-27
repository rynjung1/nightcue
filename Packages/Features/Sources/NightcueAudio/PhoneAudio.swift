import AVFoundation
import Synchronization

/// Why the phone's audio didn't start.
enum PhoneAudioError: Error {
    /// The session for this use doesn't exist yet.
    case unsupportedUse
    /// There is no output that could play, or no active session.
    case noOutput
}

/// The real session and engine. Decides nothing: the rules are in `AudioOwner`.
///
/// The only file that touches AVAudioSession or AVAudioEngine. No Now Playing info and no remote commands:
/// a locked phone must not show what is studied.
final class PhoneAudio: AudioHardware {
    /// Asked for, in seconds. Short, so that a stop is heard soon.
    private static let bufferDuration = 0.01
    /// How long a halted engine is kept, in seconds.
    private static let retirement = 1.0

    /// `@unchecked Sendable`: the calls that change an engine come one at a time, from the owner's queue.
    /// Notices only compare which engine it is.
    private struct Player: @unchecked Sendable {
        let number: Int
        let engine: AVAudioEngine
        let source: AVAudioSourceNode
    }

    /// `@unchecked Sendable`: only kept, and handed back to the notification center.
    private struct Observer: @unchecked Sendable {
        let token: any NSObjectProtocol
    }

    private struct State {
        var handler: (@Sendable (AudioNotice) -> Void)?
        /// Of the active session.
        var sampleRate: Double?
        /// On record from before its start until just before its halt.
        var player: Player?
    }

    /// Connects a sound to an engine. Tests put one in its place that fails.
    typealias Connect =
        @Sendable (
            _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void,
            _ engine: AVAudioEngine, _ sampleRate: Double, _ channels: AVAudioChannelCount
        ) throws -> AVAudioSourceNode

    private let state = Mutex(State())
    private let connect: Connect
    private let permission: @Sendable () -> MicrophonePermission
    private let notifications: NotificationCenter
    private let observers = Mutex<[Observer]>([])
    private let retired = DispatchQueue(label: "nightcue.audio.retired", qos: .utility)

    init(
        notifications: NotificationCenter = .default,
        connect: @escaping Connect = {
            try PhoneAudio.connect($0, to: $1, sampleRate: $2, channels: $3)
        },
        permission: @escaping @Sendable () -> MicrophonePermission = {
            PhoneAudio.microphonePermission()
        }
    ) {
        self.notifications = notifications
        self.connect = connect
        self.permission = permission
        // Without a queue, a notice runs on the thread that posts it, before the post returns.
        observe(AVAudioSession.routeChangeNotification) { _, notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            // One that can't be read is no reason to hurry, but still a change.
            return reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                ? .outputIsGone : .outputsMayHaveChanged
        }
        observe(AVAudioSession.mediaServicesWereLostNotification) { _, _ in .servicesReset }
        observe(AVAudioSession.mediaServicesWereResetNotification) { _, _ in .servicesReset }
        observe(AVAudioSession.interruptionNotification) { _, notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            // One that can't be read counts as a beginning, the safe side.
            return type == AVAudioSession.InterruptionType.ended.rawValue
                ? .interruptionEnded : .interruptionBegan
        }
        observe(.AVAudioEngineConfigurationChange) { phone, notification in
            // A late one from an engine that was halted must not end the next sound.
            guard let engine = notification.object as? AVAudioEngine,
                let player = phone.state.withLock({ $0.player }), engine === player.engine
            else { return nil }
            return .engineHalted(player.number)
        }
    }

    deinit {
        for observer in observers.withLock({ $0 }) { notifications.removeObserver(observer.token) }
        halt()
    }

    private func observe(
        _ name: Notification.Name,
        _ read: @escaping @Sendable (PhoneAudio, Notification) -> AudioNotice?
    ) {
        let token = notifications.addObserver(forName: name, object: nil, queue: nil) {
            [weak self] notification in
            guard let self, let notice = read(self, notification) else { return }
            state.withLock { $0.handler }?(notice)
        }
        let observer = Observer(token: token)
        observers.withLock { $0.append(observer) }
    }

    /// The engine that plays now.
    var engine: AVAudioEngine? { state.withLock { $0.player }?.engine }

    // MARK: AudioHardware

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }

    func outputs() -> Set<AudioOutput> {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return Set(outputs.map { AudioOutput(type: $0.portType.rawValue, id: $0.uid) })
    }

    func isOtherAudioPlaying() -> Bool { AVAudioSession.sharedInstance().isOtherAudioPlaying }

    func activate(_ use: AudioUse) throws -> Double {
        let session = AVAudioSession.sharedInstance()
        switch use {
        case .study:
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            // A wish. With longer buffers a stop is only heard a little later.
            try? session.setPreferredIOBufferDuration(Self.bufferDuration)
            try session.setActive(true)
        case .hearingCheck:
            // Before anything is changed.
            guard permission() == .granted else { throw HearingCheckRefusal.microphoneNotAllowed }
            try activateForNight(session)
        case .night: throw PhoneAudioError.unsupportedUse
        }
        let rate = session.sampleRate
        guard rate > 0 else { throw PhoneAudioError.noOutput }
        state.withLock { $0.sampleRate = rate }
        return rate
    }

    /// The one place for the session of the night and of the hearing check, which only says something about the
    /// night if both are the same. As tried out in S2.
    private func activateForNight(_ session: AVAudioSession) throws {
        // Without HFP, so that Bluetooth earbuds stay an output and the phone's microphone is used.
        try session.setCategory(
            .playAndRecord, mode: .default,
            options: [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker])
        try? session.setPreferredIOBufferDuration(Self.bufferDuration)
        try session.setActive(true)
        if let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            // A wish too: another microphone is better than none.
            try? session.setPreferredInput(builtIn)
        }
    }

    static func microphonePermission() -> MicrophonePermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .undetermined: .notAsked
        default: .denied
        }
    }

    static func askForMicrophone() async -> MicrophonePermission {
        _ = await AVAudioApplication.requestRecordPermission()
        return microphonePermission()
    }

    func play(
        _ number: Int, _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void
    ) throws {
        halt()
        guard let rate = state.withLock({ $0.sampleRate }) else { throw PhoneAudioError.noOutput }
        let engine = AVAudioEngine()
        let channels = engine.outputNode.outputFormat(forBus: 0).channelCount
        let source: AVAudioSourceNode
        do { source = try connect(render, engine, rate, channels) } catch {
            // It has an output already, so iOS may be reporting on it too.
            retire(engine)
            throw error
        }
        let player = Player(number: number, engine: engine, source: source)
        // Before the start, so that a halt during it is reported.
        state.withLock { $0.player = player }
        do {
            try engine.start()
        } catch {
            halt()
            throw error
        }
    }

    func halt() {
        // Off the record first: what the stop itself brings about is no news.
        let player = state.withLock { state in
            defer { state.player = nil }
            return state.player
        }
        guard let player else { return }
        player.engine.stop()
        // Lets go of `render`, here and not on the audio thread.
        player.engine.detach(player.source)
        retire(player.engine)
    }

    /// Lets go of an engine a little later. A configuration notice may still be running and hold it. Were ours
    /// not the last reference, the engine would be freed inside its own notice, which can deadlock
    /// (AVAudioEngine.h).
    private func retire(_ engine: AVAudioEngine) {
        let engine = Retired(engine: engine)
        retired.asyncAfter(deadline: .now() + Self.retirement) { withExtendedLifetime(engine) {} }
    }

    func deactivate() {
        state.withLock { $0.sampleRate = nil }
        // Fails if the session is taken or already inactive. Either way there is nothing left to do.
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    /// `@unchecked Sendable`: only kept, and then freed.
    private struct Retired: @unchecked Sendable {
        let engine: AVAudioEngine
    }

    // MARK: Channels

    /// Connects a sound straight to the output, without a mixer that could change its level.
    static func connect(
        _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void,
        to engine: AVAudioEngine, sampleRate: Double, channels: AVAudioChannelCount
    ) throws -> AVAudioSourceNode {
        guard channels > 0, sampleRate > 0,
            let layout = AVAudioChannelLayout(layoutTag: layoutTag(channels: channels))
        else { throw PhoneAudioError.noOutput }
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channelLayout: layout)
        let source = AVAudioSourceNode(format: format) { _, _, frames, list in
            // Not with UnsafeMutableAudioBufferListPointer: it looks up its type at run time.
            let count = Int(list.pointee.mNumberBuffers)
            withUnsafeMutablePointer(to: &list.pointee.mBuffers) {
                share(render, frames: Int(frames), among: .init(start: $0, count: count))
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.outputNode, format: format)
        return source
    }

    private static func layoutTag(channels: AVAudioChannelCount) -> AudioChannelLayoutTag {
        switch channels {
        case 1: kAudioChannelLayoutTag_Mono
        case 2: kAudioChannelLayoutTag_Stereo
        default: kAudioChannelLayoutTag_DiscreteInOrder | channels
        }
    }

    /// On the audio thread. A level means the sum of all channels, so each gets an equal part.
    private static func share(
        _ render: (UnsafeMutableBufferPointer<Float>) -> Void, frames: Int,
        among channels: UnsafeMutableBufferPointer<AudioBuffer>
    ) {
        guard let first = channels.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
        let sound = UnsafeMutableBufferPointer(start: first, count: frames)
        render(sound)
        let part = 1 / Float(channels.count)
        for frame in 0..<frames { sound[frame] *= part }
        for channel in 1..<max(1, channels.count) {
            channels[channel].mData?.assumingMemoryBound(to: Float.self)
                .update(from: first, count: frames)
        }
    }
}
