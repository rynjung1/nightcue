import AVFoundation

/// Fills audio buffers with one sound. Once silenced it can never sound again.
protocol SoundRenderer: AnyObject, Sendable {
    var isSilenced: Bool { get }
    /// Fades out in 10 ms, for good. Any thread may call this.
    func silence()
    /// Runs on the audio thread: no locks, no allocation.
    func render(into output: UnsafeMutablePointer<Float>, frames: Int)
}

/// Plays one sound on an engine of its own, so that restarting the recording can't bring it back. The
/// noise and the tone take the same way to the output.
@MainActor
final class SoundPlayer {
    let engine: AVAudioEngine
    /// For whoever must silence the sound without waiting for the main thread.
    let renderer: any SoundRenderer

    /// The noise and the tones of a night. Tests pass an engine in manual rendering mode.
    static func night(
        _ level: NoiseLevel, tone: NightToneLevel, engine: AVAudioEngine = AVAudioEngine()
    ) throws -> SoundPlayer {
        try SoundPlayer(engine: engine) { sampleRate, channels in
            let loop = PinkNoise.loop(level: level, sampleRate: sampleRate, channels: channels)
            return NightRenderer(
                noise: loop, tone: tone, sampleRate: sampleRate, channels: channels)
        }
    }

    /// The rising tone of a hearing check.
    static func tone(engine: AVAudioEngine = AVAudioEngine()) throws -> SoundPlayer {
        try SoundPlayer(engine: engine) { ToneRenderer(sampleRate: $0, channels: $1) }
    }

    /// Refuses outputs with more than two channels: the limit is only shown for one and two.
    private init<Renderer: SoundRenderer>(
        engine: AVAudioEngine, make: (_ sampleRate: Double, _ channels: Int) -> Renderer
    ) throws {
        self.engine = engine
        let output = engine.outputNode.outputFormat(forBus: 0)
        // As many equal channels as the output has, all the way. Spreading or folding channels in the
        // mixer would change the level.
        guard output.sampleRate > 0, (1...2).contains(output.channelCount),
            let format = AVAudioFormat(
                standardFormatWithSampleRate: output.sampleRate, channels: output.channelCount)
        else { throw AudioFailure.noOutput }
        let renderer = make(output.sampleRate, Int(output.channelCount))
        self.renderer = renderer
        let node = Self.sourceNode(renderer, format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: format)
    }

    func start() throws {
        engine.prepare()
        try engine.start()
    }

    /// Silences the sound for good and switches its engine off.
    func stop() {
        renderer.silence()
        engine.stop()
    }

    /// Not on the main actor: the audio thread calls the block.
    private nonisolated static func sourceNode<Renderer: SoundRenderer>(
        _ renderer: Renderer, format: AVAudioFormat
    ) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, buffers in
            var first: UnsafeMutablePointer<Float>?
            for buffer in UnsafeMutableAudioBufferListPointer(buffers) {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                if let first {
                    data.update(from: first, count: Int(frames))
                } else {
                    renderer.render(into: data, frames: Int(frames))
                    first = data
                }
            }
            return noErr
        }
    }
}
