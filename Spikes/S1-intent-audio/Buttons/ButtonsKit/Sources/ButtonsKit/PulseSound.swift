import Foundation

/// The loop: a soft pulse each second and a half, made in code. A WAV file in memory.
enum PulseSound {
    static let sampleRate = 44_100
    /// Peak of the pulse, in dBFS. The task allows -30 at most.
    static let peak = -30.5
    /// S1 has 660, so that nobody takes one for the other.
    static let frequency = 990.0
    static let pulseLength = 0.6
    static let loopLength = 1.5

    static func samples() -> [Int16] {
        let amplitude = pow(10, peak / 20) * Double(Int16.max)
        let pulse = Int(pulseLength * Double(sampleRate))
        return (0..<Int(loopLength * Double(sampleRate))).map { index in
            guard index < pulse else { return 0 }
            let time = Double(index) / Double(sampleRate)
            let envelope = pow(sin(.pi * Double(index) / Double(pulse)), 2)
            return Int16(amplitude * envelope * sin(2 * .pi * frequency * time))
        }
    }

    static func wav() -> Data {
        let samples = samples()
        let byteCount = UInt32(samples.count * 2)
        var data = Data()
        func append(_ value: some FixedWidthInteger) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(36 + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))  // plain PCM
        append(UInt16(1))  // mono
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(byteCount)
        samples.forEach { append($0) }
        return data
    }
}
