import AVFoundation
import Synchronization

/// How loud the tones of a night are, with all output channels added up. Never above the check.
struct NightToneLevel: Equatable, Sendable {
    /// On every output but the built-in speaker the tones stay this far below the check: one earbud may
    /// fall out, and iOS may then put both channels into the other.
    static let marginInDecibels = 6.0

    let dBFS: Double

    /// Refuses levels that aren't finite. Whatever is asked for, the result is never above the limit.
    init?(check: Double, outputs: Set<Output>, asked: Double = 0) {
        guard check.isFinite, asked.isFinite else { return nil }
        let speaker = AVAudioSession.Port.builtInSpeaker.rawValue
        let isSpeaker = !outputs.isEmpty && outputs.allSatisfy { $0.type == speaker }
        let limit = min(check, CheckRise.highest) - (isSpeaker ? 0 : Self.marginInDecibels)
        dBFS = max(-160, min(asked, limit))
    }
}

/// Plays the noise of a night, and a tone each time it is asked to. One switch silences both for good,
/// so no tone can come after a stop. Tones are never scheduled: each is asked for when it is due.
///
/// `@unchecked Sendable`: the variables without `Atomic` are touched only by the thread that renders,
/// and `noise` never changes.
final class NightRenderer: SoundRenderer, @unchecked Sendable {
    static let toneSeconds = 2.0
    static let toneFadeSeconds = 0.05

    private let noise: UnsafeMutableBufferPointer<Float>
    private let sampleRate: Double
    private let toneGain: Double
    private let toneFrames: Int
    private let step: Float
    private var position = 0
    private var gain: Float = 0
    private var tonePosition: Int
    private var tonesTaken = 0
    private let tonesAsked = Atomic<Int>(0)
    private let silenced = Atomic<Bool>(false)

    init(noise loop: [Float], tone: NightToneLevel, sampleRate: Double, channels: Int) {
        noise = .allocate(capacity: loop.count)
        _ = noise.initialize(from: loop)
        self.sampleRate = sampleRate
        toneGain = pow(10, tone.dBFS / 20) / Double(channels)
        toneFrames = Int(Self.toneSeconds * sampleRate)
        tonePosition = toneFrames
        step = Float(1 / (0.01 * sampleRate))  // 10 ms from silence to full, and back
    }

    deinit { noise.deallocate() }

    var isSilenced: Bool { silenced.load(ordering: .acquiring) }

    func silence() { silenced.store(true, ordering: .releasing) }

    /// Plays one tone from the next buffer on, unless one is still sounding. False after a stop.
    func playTone() -> Bool {
        guard !isSilenced else { return false }
        tonesAsked.add(1, ordering: .releasing)
        return true
    }

    func render(into output: UnsafeMutablePointer<Float>, frames: Int) {
        let asked = tonesAsked.load(ordering: .acquiring)
        if asked != tonesTaken {
            tonesTaken = asked
            if tonePosition >= toneFrames { tonePosition = 0 }
        }
        let target: Float = isSilenced ? 0 : 1
        for frame in 0..<frames {
            gain = target > gain ? min(gain + step, target) : max(gain - step, target)
            output[frame] = (noise[position] + toneSample()) * gain
            position += 1
            if position == noise.count { position = 0 }
        }
    }

    private func toneSample() -> Float {
        guard tonePosition < toneFrames else { return 0 }
        let fromStart = Double(tonePosition) / sampleRate
        let toEnd = Self.toneSeconds - fromStart
        let fade = min(1, fromStart / Self.toneFadeSeconds, toEnd / Self.toneFadeSeconds)
        let sample = Tone.sample(at: tonePosition, sampleRate: sampleRate)
        tonePosition += 1
        return Float(toneGain * fade * sample)
    }
}
