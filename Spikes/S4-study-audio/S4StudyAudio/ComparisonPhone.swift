import AVFoundation
import NightcueCore
import Synchronization

/// The two sessions of the module, which it doesn't show. Copies: a test compares them with the module's.
enum SessionCopy {
    static let bufferDuration = 0.01

    static func activate(_ session: Setting.Session) throws {
        let audio = AVAudioSession.sharedInstance()
        switch session {
        case .study:
            try audio.setCategory(.playback, mode: .default, options: .mixWithOthers)
        case .night:
            try audio.setCategory(
                .playAndRecord, mode: .default,
                options: [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker])
        }
        try? audio.setPreferredIOBufferDuration(bufferDuration)
        try audio.setActive(true)
        if session == .night,
            let builtIn = audio.availableInputs?.first(where: { $0.portType == .builtInMic })
        {
            try? audio.setPreferredInput(builtIn)
        }
    }
}

/// One part of the comparison: a loop at one level, with soft edges. Falls silent by itself, should nobody end it.
///
/// `@unchecked Sendable`: `samples` never changes, and only the audio thread uses the variables.
final class PartSound: @unchecked Sendable {
    /// In seconds.
    static let fade = 0.05
    static let longest = 10.0
    /// In dBFS. No sound of S4's own is louder.
    static let loudest = -20.0

    private let samples: [Float]
    private let gain: Float
    private let step: Float
    private let mostFrames: Int
    private let isWanted = Atomic(false)
    private let isAudible = Atomic(false)
    private var position = 0
    private var part: Float = 0

    init(samples: [Float], sampleRate: Double, level: Double) {
        self.samples = samples
        gain = level.isFinite ? Float(pow(10, min(level, Self.loudest) / 20)) : 0
        step = Float(1 / (Self.fade * sampleRate))
        mostFrames = Int(Self.longest * sampleRate)
    }

    func start() { isWanted.store(true, ordering: .relaxed) }
    func stop() { isWanted.store(false, ordering: .relaxed) }
    /// Whether anything was heard in the last piece.
    var isHeard: Bool { isAudible.load(ordering: .relaxed) }

    /// On the audio thread. It begins with the loop's first sample.
    func render(into output: UnsafeMutableBufferPointer<Float>) {
        let isWanted = isWanted.load(ordering: .relaxed)
        samples.withUnsafeBufferPointer { samples in
            for index in output.indices {
                let goal: Float = isWanted && position < mostFrames ? 1 : 0
                part = part < goal ? min(goal, part + step) : max(goal, part - step)
                guard part > 0, !samples.isEmpty else {
                    output[index] = 0
                    continue
                }
                let sample = samples[position % samples.count]
                output[index] = sample.isFinite ? min(max(sample, -1), 1) * gain * part : 0
                position += 1
            }
        }
        isAudible.store(part > 0, ordering: .relaxed)
    }
}

/// The real phone, for the comparison. The module's player and check must be off meanwhile.
@MainActor final class ComparisonPhone: ComparisonHardware {
    enum Failure: Error { case noSound, noInput }

    /// How long to wait for the first samples of an input or a sound, in seconds.
    private static let longestWait = 2.0
    /// An open input that has delivered nothing for longer isn't open, in seconds.
    private static let longestInputGap = 0.5
    /// How long a halted engine is kept, as in the module: a notice of iOS may still hold it.
    private static let retirement = 1.0

    private let permission: () -> Bool
    private var sound: (engine: AVAudioEngine, source: AVAudioSourceNode, part: PartSound)?
    private var recorder: (engine: AVAudioEngine, last: LastSamples)?
    /// Whether the session was activated here, or may have been.
    private var isActive = false

    init(permission: @escaping () -> Bool) { self.permission = permission }

    var isMicrophoneAllowed: Bool { permission() }
    var isOtherAudioPlaying: Bool { AVAudioSession.sharedInstance().isOtherAudioPlaying }
    var isSounding: Bool { sound?.engine.isRunning == true }
    var isInputAsWanted: Bool {
        guard let recorder else { return true }
        return recorder.engine.isRunning && recorder.last.isRecent(within: Self.longestInputGap)
    }
    var format: String {
        let channels = sound?.engine.outputNode.outputFormat(forBus: 0).channelCount ?? 0
        return "\(channels) channels, \(Int(AVAudioSession.sharedInstance().sampleRate)) Hz"
    }
    var outputs: [OutputMemory.Output] { OutputMemory.readCurrent() }
    var inputs: String { Self.describeInputs() }

    static func describeInputs() -> String {
        let types = AVAudioSession.sharedInstance().currentRoute.inputs.map(\.portType.rawValue)
        return types.isEmpty ? "none" : types.joined(separator: "+")
    }

    func prepare(_ setting: Setting, _ sound: SignatureID, level: Double) async throws {
        halt()
        isActive = true
        try SessionCopy.activate(setting.session)
        if setting.isInputOpen { try await openInput() }
        let rate = AVAudioSession.sharedInstance().sampleRate
        try Task.checkCancellation()
        let engine = AVAudioEngine()
        let channels = engine.outputNode.outputFormat(forBus: 0).channelCount
        guard let samples = SignatureCatalog.samples(for: sound, sampleRate: rate),
            let format = Self.format(rate, channels: channels)
        else { throw Failure.noSound }
        let part = PartSound(samples: samples, sampleRate: rate, level: level)
        let source = Self.source(of: part, format)
        engine.attach(source)
        // As in the module: no mixer, which could change the level.
        engine.connect(source, to: engine.outputNode, format: format)
        self.sound = (engine, source, part)
        try engine.start()
    }

    /// Returns once samples arrive.
    private func openInput() async throws {
        let engine = AVAudioEngine()
        guard engine.inputNode.outputFormat(forBus: 0).channelCount > 0 else {
            throw Failure.noInput
        }
        let last = LastSamples()
        Self.listen(to: engine.inputNode, last)
        recorder = (engine, last)
        try engine.start()
        let end = ContinuousClock.now + .seconds(Self.longestWait)
        while !last.isRecent(within: Self.longestInputGap) {
            guard .now < end else { throw Failure.noInput }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// When samples came last, and nothing about them.
    private final class LastSamples: Sendable {
        private let time = Atomic<UInt64>(0)
        func note() { time.store(Self.now(), ordering: .relaxed) }
        func isRecent(within seconds: Double) -> Bool {
            let (last, now) = (time.load(ordering: .relaxed), Self.now())
            return last > 0 && (last >= now || Double(now - last) / 1e9 <= seconds)
        }
        private static func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }
    }

    private static func format(_ rate: Double, channels: AVAudioChannelCount) -> AVAudioFormat? {
        let tag: AudioChannelLayoutTag? =
            switch channels {
            case 0: nil
            case 1: kAudioChannelLayoutTag_Mono
            case 2: kAudioChannelLayoutTag_Stereo
            default: kAudioChannelLayoutTag_DiscreteInOrder | channels
            }
        guard rate > 0, let tag, let layout = AVAudioChannelLayout(layoutTag: tag) else {
            return nil
        }
        return AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: layout)
    }

    /// The samples are thrown away unread. Not on the main actor, as an audio thread calls the block.
    private nonisolated static func listen(to input: AVAudioInputNode, _ last: LastSamples) {
        input.installTap(onBus: 0, bufferSize: 4800, format: nil) { _, _ in last.note() }
    }

    private nonisolated static func source(
        of part: PartSound, _ format: AVAudioFormat
    ) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list in
            share(part, frames: Int(frames), among: UnsafeMutableAudioBufferListPointer(list))
            return noErr
        }
    }

    /// As in the module: a level means the sum of all channels, so each gets an equal part.
    nonisolated static func share(
        _ part: PartSound, frames: Int, among channels: UnsafeMutableAudioBufferListPointer
    ) {
        guard let first = channels.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
        part.render(into: UnsafeMutableBufferPointer(start: first, count: frames))
        let share = 1 / Float(channels.count)
        for frame in 0..<frames { first[frame] *= share }
        for channel in channels.dropFirst() {
            channel.mData?.assumingMemoryBound(to: Float.self).update(from: first, count: frames)
        }
    }

    func play() { sound?.part.start() }

    func fadeOut() async {
        guard let part = sound?.part else { return }
        part.stop()
        let end = ContinuousClock.now + .seconds(PartSound.fade + 0.2)
        while part.isHeard, .now < end { try? await Task.sleep(for: .milliseconds(5)) }
    }

    func end() {
        let wasOn = isActive || sound != nil || recorder != nil
        isActive = false
        halt()
        // Not if the module may have the session by now.
        if wasOn { try? AVAudioSession.sharedInstance().setActive(false) }
    }

    private func halt() {
        if let sound {
            sound.part.stop()
            sound.engine.stop()
            sound.engine.detach(sound.source)
            retire(sound.engine)
        }
        sound = nil
        if let recorder {
            recorder.engine.inputNode.removeTap(onBus: 0)
            recorder.engine.stop()
            retire(recorder.engine)
        }
        recorder = nil
    }

    private func retire(_ engine: AVAudioEngine) {
        Task {
            try? await Task.sleep(for: .seconds(Self.retirement))
            withExtendedLifetime(engine) {}
        }
    }
}
