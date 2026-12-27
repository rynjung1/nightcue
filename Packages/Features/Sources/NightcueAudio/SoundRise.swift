import Foundation
import NightcueCore

/// How a sound rises by itself, from the level it starts at. It holds its level in the sound's rests, where
/// nobody could hear that it has become louder.
struct SoundRise {
    /// In dB per second of rendered sound, up to `slowFrom` and from there on.
    static let fast = 5.0
    static let slow = 1.5
    /// How long the sound goes on at `top`, in seconds of rendered sound.
    static let longestTop = 5.0
    /// The sound is loud where the RMS of so many seconds around a moment is at most so many dB below that of
    /// its loudest moment.
    static let window = 0.1
    static let loudRange = 10.0

    let top: DBFS
    let slowFrom: DBFS
    /// The same unless only the phone's own speaker plays: in headphones it could be heard much earlier.
    let slowFromInHeadphones: DBFS

    /// The one to use in headphones, whatever the source is said to be.
    var inHeadphones: SoundRise {
        let level = DBFS(value: min(slowFrom.value, slowFromInHeadphones.value))
        return SoundRise(top: top, slowFrom: level, slowFromInHeadphones: level)
    }

    /// For every sample of a loop, whether the sound is loud there. Nowhere if the rate makes no sense.
    static func loudParts(of samples: [Float], sampleRate: Double) -> [Bool] {
        let count = samples.count
        guard count > 0 else { return [] }
        guard SoundRenderer.isUsable(sampleRate) else {
            return [Bool](repeating: false, count: count)
        }
        let window = min(count, max(1, Int(Self.window * sampleRate)))
        let square = { (index: Int) in Double(samples[index]) * Double(samples[index]) }
        // The sum over the window around each sample, across the end of the loop too.
        var sum = 0.0
        for offset in 0..<window { sum += square((offset - window / 2 + count) % count) }
        var sums: [Double] = []
        sums.reserveCapacity(count)
        for index in 0..<count {
            sums.append(sum)
            let first = (index - window / 2 + count) % count
            sum += square((first + window) % count) - square(first)
        }
        let least = (sums.max() ?? 0) * pow(10, -loudRange / 10)
        return sums.map { $0 > 0 && $0 >= least }
    }
}
