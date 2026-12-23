import Foundation
import Synchronization

/// The soft tone of the hearing check, and later of the night: a 500 Hz sine. Its level is its gain in
/// dBFS, and no sample is louder than that.
enum Tone {
    static let frequency = 500.0

    static func sample(at frame: Int, sampleRate: Double) -> Double {
        // Whole periods fit in a second, so the frame can wrap there without a jump.
        let position = Double(frame % Int(sampleRate)) / sampleRate
        return sin(2 * .pi * frequency * position)
    }
}

/// How loud the tone of a hearing check is at each moment with all output channels added up, counted in frames of rendered audio. A
/// blocked main thread can't change it.
struct CheckRise: Sendable {
    static let lowest = -80.0
    static let highest = -20.0
    static let decibelsPerSecond = 3.0
    /// It stays at the lowest level this long, and at the highest one this long before it ends.
    static let firstSeconds = 0.1
    static let lastSeconds = 8.0

    let sampleRate: Double

    var length: Int {
        let rise = (Self.highest - Self.lowest) / Self.decibelsPerSecond
        return Int((Self.firstSeconds + rise + Self.lastSeconds) * sampleRate)
    }

    /// Digital silence, -160, before the first frame.
    func dBFS(at frame: Int) -> Double {
        guard frame >= 0 else { return -160 }
        let rising = max(0, Double(frame) / sampleRate - Self.firstSeconds)
        return min(Self.lowest + Self.decibelsPerSecond * rising, Self.highest)
    }
}

/// Plays the rising tone once. It ends by itself, and once silent it can never sound again.
///
/// `@unchecked Sendable`: `position` and `envelope` are touched only by the thread that renders. The
/// rest is constant or atomic.
final class ToneRenderer: SoundRenderer, @unchecked Sendable {
    private let rise: CheckRise
    private let step: Double
    private let channels: Double
    private var position = 0
    private var envelope = 0.0
    private let latest = Atomic<Int>(-1)
    private let silenced = Atomic<Bool>(false)

    init(sampleRate: Double, channels: Int) {
        self.channels = Double(channels)
        rise = CheckRise(sampleRate: sampleRate)
        step = 1 / (0.01 * sampleRate)  // 10 ms from silence to full, and back
    }

    var isSilenced: Bool { silenced.load(ordering: .acquiring) }

    func silence() { _ = silenceIfSounding() }

    /// The first frame of the buffer rendered last. -1 before the first one.
    var latestFrame: Int { latest.load(ordering: .acquiring) }

    /// Silences the tone and returns the level that was sounding, or nil if it had already ended or
    /// been silenced. `delay` is the time in seconds from rendering to hearing.
    ///
    /// Never too high: it takes the start of the latest buffer, because what comes after that can't
    /// have been heard yet.
    func heard(delay: Double) -> Double? {
        let frame = latestFrame
        guard silenceIfSounding() else { return nil }
        guard frame >= 0 else { return -160 }
        return rise.dBFS(at: frame - Int((max(0, delay) * rise.sampleRate).rounded(.up)))
    }

    /// True for the one caller that ends the tone.
    private func silenceIfSounding() -> Bool {
        silenced.compareExchange(expected: false, desired: true, ordering: .acquiringAndReleasing)
            .exchanged
    }

    /// Runs on the audio thread: no locks, no allocation.
    func render(into output: UnsafeMutablePointer<Float>, frames: Int) {
        latest.store(position, ordering: .releasing)
        if position >= rise.length { silence() }
        let target: Double = isSilenced ? 0 : 1
        for frame in 0..<frames {
            envelope =
                target > envelope ? min(envelope + step, target) : max(envelope - step, target)
            if envelope == 0 {
                output[frame] = 0
            } else {
                let gain = pow(10, rise.dBFS(at: position) / 20) / channels * envelope
                output[frame] = Float(gain * Tone.sample(at: position, sampleRate: rise.sampleRate))
            }
            position += 1
        }
    }
}
