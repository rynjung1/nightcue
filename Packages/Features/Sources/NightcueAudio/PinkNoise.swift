import Foundation
import NightcueCore
import Synchronization

/// The quiet noise of a night.
enum PinkNoise {
    /// In dBFS, whatever is asked for.
    static let highest = -30.0
    static let loopSeconds = 10
    /// No sample is louder than so many times the level: 18 dB, so -12 dBFS at the highest level.
    static let highestCrest = 7.9

    /// A loop whose loudest second, at any position and across its end, is at `level`; at most at -30 dBFS. Empty if
    /// the rate makes no sense.
    static func loop(level: DBFS, sampleRate: Double) throws -> [Float] {
        let checked = try Levels.checked(level)
        guard SoundRenderer.isUsable(sampleRate) else { return [] }
        let gain = Double(Levels.gain(of: DBFS(value: min(checked.value, highest))))
        let limit = gain * highestCrest
        return unit(sampleRate: sampleRate).map { Float(max(-limit, min($0 * gain, limit))) }
    }

    /// The last one that was made, because it takes a moment and is the same each time.
    private static let made = Mutex<(sampleRate: Double, loop: [Double])?>(nil)

    /// A loop whose loudest second is 0.01 dB below 1, so that rounding can't lift it above a level.
    private static func unit(sampleRate: Double) -> [Double] {
        if let made = made.withLock({ $0 }), made.sampleRate == sampleRate { return made.loop }
        let second = Int(sampleRate)
        let count = second * loopSeconds
        let blend = second / 10
        let raw = samples(count: count + blend, sampleRate: sampleRate)

        // What would follow the loop goes over into its beginning, so that the seam can't be heard.
        var loop = Array(raw[0..<count])
        for index in 0..<blend {
            let position = Double(index) / Double(blend) * .pi / 2
            loop[index] = raw[index] * sin(position) + raw[count + index] * cos(position)
        }
        let loudest = loudestSecond(of: loop, sampleRate: sampleRate)
        let scale = loudest > 0 ? 0.9988 / loudest : 0
        for index in loop.indices { loop[index] *= scale }
        made.withLock { [loop] in $0 = (sampleRate, loop) }
        return loop
    }

    /// `noise` itself, or turned down if any second of it is louder than `highest`. Moments that are louder than the
    /// loudest in a `loop` at that level are cut off there. Also makes it finite.
    static func limited(_ noise: [Float], sampleRate: Double) -> [Float] {
        let gain = Double(Levels.gain(of: DBFS(value: highest)))
        let limit = Float(gain * highestCrest)
        let clean = noise.map { $0.isFinite ? min(max($0, -limit), limit) : 0 }
        guard SoundRenderer.isUsable(sampleRate) else { return [] }
        let loudest = loudestSecond(of: clean.map(Double.init), sampleRate: sampleRate)
        guard loudest > gain else { return clean }
        let scale = Float(gain * 0.9988 / loudest)
        return clean.map { $0 * scale }
    }

    /// The highest RMS of any second of a loop, also across its end. A shorter loop comes more than once in it.
    private static func loudestSecond(of loop: [Double], sampleRate: Double) -> Double {
        guard !loop.isEmpty else { return 0 }
        let second = Int(sampleRate)
        // Whole passes, and a window of what is left.
        let (passes, length) = second.quotientAndRemainder(dividingBy: loop.count)
        var sum = 0.0
        for sample in loop { sum += Double(passes) * sample * sample }
        for sample in loop[0..<length] { sum += sample * sample }
        var highest = sum
        for start in loop.indices {
            let entering = loop[(start + length) % loop.count]
            sum += entering * entering - loop[start] * loop[start]
            highest = max(highest, sum)
        }
        return (highest / Double(second)).squareRoot()
    }

    /// White noise through Paul Kellet's pink filter, then a 20 Hz high-pass. The same each time.
    private static func samples(count: Int, sampleRate: Double) -> [Double] {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        var (low, middle, high) = (0.0, 0.0, 0.0)
        var (previous, output) = (0.0, 0.0)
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
