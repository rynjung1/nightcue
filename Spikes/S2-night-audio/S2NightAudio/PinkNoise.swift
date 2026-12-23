import Foundation
import Synchronization

/// How loud the noise is, as the RMS of its loudest second with all output channels added up, because
/// iOS may fold them into one. Never above `highest`.
struct NoiseLevel: Equatable, Sendable {
    static let highest = -30.0

    let dBFS: Double

    /// Refuses NaN, infinite and above-0 levels. Other levels above `highest` count as `highest`.
    init?(_ dBFS: Double) {
        guard dBFS.isFinite, dBFS <= 0 else { return nil }
        self.dBFS = max(-160, min(dBFS, Self.highest))
    }

    var gain: Double { pow(10, dBFS / 20) }
}

/// Makes a loop of pink noise for each of `channels` equal channels. Added up, their loudest one-second
/// window, wherever it starts, is at `level`.
enum PinkNoise {
    static let loopSeconds = 10
    /// No sample is louder than this many times the level: 18 dB, so -12 dBFS at the highest level.
    static let highestCrest = 7.9

    static func loop(level: NoiseLevel, sampleRate: Double, channels: Int) -> [Float] {
        let second = max(1, Int(sampleRate))
        let count = second * loopSeconds
        let fade = second / 10
        let raw = samples(count: count + fade, sampleRate: sampleRate)

        // Blend what follows the loop into its beginning, so that the seam can't be heard.
        var loop = Array(raw[0..<count])
        for index in 0..<fade {
            let position = Double(index) / Double(fade) * .pi / 2
            loop[index] = raw[index] * sin(position) + raw[count + index] * cos(position)
        }

        let loudest = loudestWindow(of: loop, length: second)
        guard loudest > 0 else { return [Float](repeating: 0, count: count) }
        // 0.01 dB lower, so that rounding can't lift the result above the level.
        let gain = level.gain / Double(channels)
        let scale = gain * 0.9988 / loudest
        let limit = gain * highestCrest
        return loop.map { Float(max(-limit, min($0 * scale, limit))) }
    }

    /// The highest RMS of any `length` samples in a row, also across the seam.
    private static func loudestWindow(of loop: [Double], length: Int) -> Double {
        var sum = 0.0
        for sample in loop[0..<length] { sum += sample * sample }
        var highest = sum
        for start in 0..<loop.count {
            let entering = loop[(start + length) % loop.count]
            sum += entering * entering - loop[start] * loop[start]
            highest = max(highest, sum)
        }
        return (highest / Double(length)).squareRoot()
    }

    /// White noise through Paul Kellet's pink filter, then a 20 Hz high-pass.
    private static func samples(count: Int, sampleRate: Double) -> [Double] {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        var low = 0.0
        var middle = 0.0
        var high = 0.0
        var previous = 0.0
        var output = 0.0
        let keep = exp(-2 * .pi * 20 / sampleRate)
        var result: [Double] = []
        result.reserveCapacity(count)
        // The first second lets the filters settle and is thrown away.
        let settling = Int(sampleRate)
        for index in 0..<(count + settling) {
            seed ^= seed << 13
            seed ^= seed >> 7
            seed ^= seed << 17
            let white = Double(seed >> 11) / Double(1 << 52) - 1
            low = 0.99765 * low + white * 0.0990460
            middle = 0.96300 * middle + white * 0.2965164
            high = 0.57000 * high + white * 1.0526913
            let pink = low + middle + high + white * 0.1848
            output = keep * (output + pink - previous)
            previous = pink
            if index >= settling { result.append(output) }
        }
        return result
    }
}

/// Fills the audio buffers. Once silenced it can never sound again.
///
/// `@unchecked Sendable`: `position` and `gain` are touched only by the thread that renders, `samples`
/// never changes, and `silenced` is atomic.
final class NoiseRenderer: SoundRenderer, @unchecked Sendable {
    private let samples: UnsafeMutableBufferPointer<Float>
    private let step: Float
    private var position = 0
    private var gain: Float = 0
    private let silenced = Atomic<Bool>(false)

    init(samples loop: [Float], sampleRate: Double) {
        samples = .allocate(capacity: loop.count)
        _ = samples.initialize(from: loop)
        step = Float(1 / (0.01 * sampleRate))  // 10 ms from silence to full, and back
    }

    deinit { samples.deallocate() }

    var isSilenced: Bool { silenced.load(ordering: .acquiring) }

    /// Fades out in 10 ms, for good. Any thread may call this.
    func silence() { silenced.store(true, ordering: .releasing) }

    /// Runs on the audio thread: no locks, no allocation.
    func render(into output: UnsafeMutablePointer<Float>, frames: Int) {
        let target: Float = silenced.load(ordering: .acquiring) ? 0 : 1
        for frame in 0..<frames {
            gain = target > gain ? min(gain + step, target) : max(gain - step, target)
            output[frame] = samples[position] * gain
            position += 1
            if position == samples.count { position = 0 }
        }
    }
}
