import Foundation

/// The loudness of 100 ms of input.
struct Level: Equatable, Sendable {
    /// What a microphone that is running but muted or broken gives. A real room is louder.
    static let digitalSilence = -160.0

    var start: Date
    /// Finite and in -160...0. Digital silence is -160.
    var dBFS: Double
}

/// Cuts the input into windows of exactly 100 ms, counted in frames, whatever size the buffers have.
struct LevelMeter: Sendable {
    private let sampleRate: Double
    private let framesPerWindow: Int
    private var start = Date.distantPast
    private var frames = 0
    private var sum = 0.0

    /// Nil if 100 ms isn't a whole number of frames.
    init?(sampleRate: Double) {
        let frames = sampleRate / 10
        guard frames >= 1, frames < 1_000_000, frames == frames.rounded() else { return nil }
        self.sampleRate = sampleRate
        framesPerWindow = Int(frames)
    }

    /// Adds one buffer that began at `time`, and returns the windows it completed. A frame counts as
    /// the mean power of its channels; a sample that isn't finite counts as silence.
    mutating func add(_ channels: [UnsafeBufferPointer<Float>], at time: Date) -> [Level] {
        guard let count = channels.map(\.count).min() else { return [] }
        var levels: [Level] = []
        for frame in 0..<count {
            if frames == 0 { start = time.addingTimeInterval(Double(frame) / sampleRate) }
            var power = 0.0
            for channel in channels where channel[frame].isFinite {
                power += Double(channel[frame]) * Double(channel[frame])
            }
            sum += power / Double(channels.count)
            frames += 1
            if frames == framesPerWindow {
                levels.append(Level(start: start, dBFS: Self.dBFS(power: sum / Double(frames))))
                frames = 0
                sum = 0
            }
        }
        return levels
    }

    private static func dBFS(power: Double) -> Double {
        guard power > 0 else { return Level.digitalSilence }
        return max(Level.digitalSilence, min(10 * log10(power), 0))
    }
}
