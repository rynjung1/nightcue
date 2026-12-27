import Accelerate
import Foundation

/// Measures sounds for the acceptance tests. Knows nothing about how they are made.
enum SoundAnalysis {
    /// Padded so far that sounds of up to 5 s at 48 kHz don't wrap around when they are compared.
    private static let log2Size = vDSP_Length(19)
    private static let size = 1 << 19

    struct Spectrum {
        var real: [Float]
        var imaginary: [Float]

        /// The energy at each frequency from 0 up to half the sample rate.
        func energies() -> [Double] {
            (0..<real.count / 2).map { bin -> Double in
                let x = Double(real[bin])
                let y = Double(imaginary[bin])
                return x * x + y * y
            }
        }
    }

    static func spectrum(_ samples: [Float]) -> Spectrum {
        precondition(samples.count <= size / 2)
        var real = samples + [Float](repeating: 0, count: size - samples.count)
        var imaginary = [Float](repeating: 0, count: size)
        transform(&real, &imaginary, FFTDirection(FFT_FORWARD))
        return Spectrum(real: real, imaginary: imaginary)
    }

    private static func transform(
        _ real: inout [Float], _ imaginary: inout [Float], _ direction: FFTDirection
    ) {
        guard let setup = vDSP_create_fftsetup(log2Size, FFTRadix(kFFTRadix2)) else { return }
        defer { vDSP_destroy_fftsetup(setup) }
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                guard let realBase = real.baseAddress, let imaginaryBase = imaginary.baseAddress
                else { return }
                var split = DSPSplitComplex(realp: realBase, imagp: imaginaryBase)
                vDSP_fft_zip(setup, &split, 1, log2Size, direction)
            }
        }
    }

    /// The share of the energy between two frequencies, 0...1.
    static func energyShare(
        _ samples: [Float], sampleRate: Double, from low: Double, to high: Double
    ) -> Double {
        let energies = spectrum(samples).energies()
        let step = sampleRate / Double(size)
        var inside = 0.0
        var all = 0.0
        for (bin, energy) in energies.enumerated() {
            all += energy
            if (low...high).contains(Double(bin) * step) { inside += energy }
        }
        return all > 0 ? inside / all : 0
    }

    /// The loudest 200 ms with A-weighting, which follows how well an ear hears each frequency, in dB.
    static func loudestMoment(_ samples: [Float], sampleRate: Double) -> Double {
        let heard = weighted(samples, sampleRate: sampleRate)
        let window = min(Int(sampleRate / 5), heard.count)
        guard window > 0 else { return -.infinity }
        var sum = 0.0
        var loudest = 0.0
        for index in heard.indices {
            sum += heard[index] * heard[index]
            if index >= window { sum -= heard[index - window] * heard[index - window] }
            loudest = max(loudest, sum)
        }
        return 10 * log10(loudest / Double(window))
    }

    /// The samples as an ear hears them.
    private static func weighted(_ samples: [Float], sampleRate: Double) -> [Double] {
        var spectrum = spectrum(samples)
        let step = sampleRate / Double(size)
        for bin in 0..<size {
            let frequency = Double(min(bin, size - bin)) * step
            let gain = bin == 0 ? 0 : Float(pow(10, weighting(at: frequency) / 20))
            spectrum.real[bin] *= gain
            spectrum.imaginary[bin] *= gain
        }
        transform(&spectrum.real, &spectrum.imaginary, FFTDirection(FFT_INVERSE))
        return spectrum.real.prefix(samples.count).map { Double($0) / Double(size) }
    }

    /// The strongest frequency, in Hz.
    static func strongestTone(_ samples: [Float], sampleRate: Double) -> Double {
        let energies = spectrum(samples).energies()
        let strongest = energies.indices.max { energies[$0] < energies[$1] } ?? 0
        return Double(strongest) * sampleRate / Double(size)
    }

    /// A-weighting in dB (IEC 61672), 0 at 1 kHz.
    static func weighting(at frequency: Double) -> Double {
        let square = frequency * frequency
        let top = 12_194.0 * 12_194.0 * square * square
        let bottom =
            (square + 20.6 * 20.6)
            * ((square + 107.7 * 107.7) * (square + 737.9 * 737.9)).squareRoot()
            * (square + 12_194.0 * 12_194.0)
        return 20 * log10(top / bottom) + 2.0
    }

    /// How alike two sounds are at their best alignment: 1 for the same sound at any level or delay, 0
    /// for unrelated ones.
    static func likeness(_ first: [Float], _ second: [Float]) -> Double {
        let one = spectrum(first)
        let two = spectrum(second)
        var real = [Float](repeating: 0, count: size)
        var imaginary = [Float](repeating: 0, count: size)
        for bin in 0..<size {
            real[bin] = one.real[bin] * two.real[bin] + one.imaginary[bin] * two.imaginary[bin]
            imaginary[bin] =
                one.imaginary[bin] * two.real[bin] - one.real[bin] * two.imaginary[bin]
        }
        transform(&real, &imaginary, FFTDirection(FFT_INVERSE))
        let highest = real.reduce(0) { max($0, abs($1)) }
        let scale = (energy(first) * energy(second)).squareRoot() * Double(size)
        return scale > 0 ? Double(highest) / scale : 1
    }

    static func energy(_ samples: [Float]) -> Double {
        samples.reduce(0) { $0 + Double($1) * Double($1) }
    }

    /// The RMS of each whole 10 ms.
    static func envelope(_ samples: [Float], sampleRate: Double) -> [Double] {
        let window = Int(sampleRate / 100)
        return (0..<samples.count / window).map {
            let part = Array(samples[($0 * window)..<(($0 + 1) * window)])
            return (energy(part) / Double(window)).squareRoot()
        }
    }
}
