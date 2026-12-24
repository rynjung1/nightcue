import Foundation

/// Turns a recipe into samples by adding up sine tones. The same recipe always gives the same samples.
enum SignatureSynth {
    /// The A-weighted level of the loudest moment of every sound, in dBFS. The moment counts and not the
    /// mean, because it is what is heard first in a check and what could wake at night.
    static let loudness = -19.0
    private static let momentSeconds = 0.2
    private static let vibratoFrequency = 5.0

    static func render(_ recipe: SignatureRecipe, sampleRate: Double) -> [Float] {
        let count = Int((recipe.seconds * sampleRate).rounded())
        var sum = [Double](repeating: 0, count: count)
        // The same sound as an ear hears it: each tone weighted by its frequency.
        var heard = sum
        for note in recipe.notes {
            for (index, partial) in recipe.timbre.partials.enumerated() {
                add(
                    partial, of: note, recipe.timbre,
                    // Tones that begin at the same point would add up to a peak.
                    phase: Double(index * index) * 0.618, sampleRate: sampleRate, to: &sum, &heard)
            }
        }
        let power = loudestPower(of: heard, window: Int(momentSeconds * sampleRate))
        guard power > 0 else { return [] }
        let peak = sum.reduce(0) { max($0, abs($1)) }
        // No recipe reaches the second limit; it is there so that a level can never be passed.
        let gain = min(pow(10, loudness / 20) / power.squareRoot(), 0.999 / peak)
        return sum.map { Float($0 * gain) }
    }

    /// The mean power of the loudest `window` samples in a row.
    private static func loudestPower(of samples: [Double], window: Int) -> Double {
        var sum = 0.0
        var loudest = 0.0
        // `while`, here and in `add`: without optimization, `for` looks up a type for every sample, behind a
        // lock that all threads share. That made tests that run at the same time too slow.
        var index = 0
        while index < samples.count {
            sum += samples[index] * samples[index]
            if index >= window { sum -= samples[index - window] * samples[index - window] }
            loudest = max(loudest, sum)
            index += 1
        }
        return loudest / Double(window)
    }

    private static func add(
        _ partial: Partial, of note: Note, _ timbre: Timbre, phase: Double, sampleRate: Double,
        to sum: inout [Double], _ heard: inout [Double]
    ) {
        let first = Int((note.start * sampleRate).rounded(.up))
        let last = min(Int((note.start + note.length) * sampleRate), sum.count - 1)
        guard first <= last else { return }
        var phase = phase
        var frequency = note.frequency * partial.ratio
        var weight = weighting(at: frequency)
        var frame = first
        while frame <= last {
            let time = Double(frame) / sampleRate - note.start
            if let end = note.glidesTo {
                let way = ease(time / note.length)
                frequency = partial.ratio * note.frequency * pow(end / note.frequency, way)
                weight = weighting(at: frequency)
            }
            let shape =
                ease(time / timbre.attack) * ease((note.length - time) / timbre.release)
                * exp(-time / partial.decay)
            let sample = note.gain * partial.gain * shape * sin(phase)
            sum[frame] += sample
            heard[frame] += sample * weight
            let sway = 1 + timbre.vibrato * sin(2 * .pi * vibratoFrequency * time)
            phase += 2 * .pi * frequency * sway / sampleRate
            frame += 1
        }
    }

    /// From 0 to 1 without a corner.
    private static func ease(_ x: Double) -> Double { (1 - cos(.pi * min(max(x, 0), 1))) / 2 }

    /// A-weighting as a gain (IEC 61672), 1 at 1 kHz.
    static func weighting(at frequency: Double) -> Double {
        let square = frequency * frequency
        let low = square + 20.6 * 20.6
        let middle = ((square + 107.7 * 107.7) * (square + 737.9 * 737.9)).squareRoot()
        let high = square + 12_194.0 * 12_194.0
        return 1.2589 * 12_194.0 * 12_194.0 * square * square / (low * middle * high)
    }
}
