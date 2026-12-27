import Foundation
import NightcueCore
import Synchronization

/// Plays one sound at a level, sample by sample. The only place where a level becomes sound.
///
/// `setLevel`, `stop` and `isFinished` may be used from any thread. `render` belongs to one thread, the
/// audio thread: it doesn't allocate, lock, or call anything that may wait.
///
/// `@unchecked Sendable`: other threads touch only the atomics. `samples` never changes, and the
/// variables are used by `render` alone.
final class SoundRenderer: @unchecked Sendable {
    /// Every change of level takes this long at most, in seconds of rendered sound.
    static let fade = 0.01
    /// A sound that doesn't loop ends by then.
    static let longestPass = 5.0

    private let samples: UnsafeMutableBufferPointer<Float>
    private let loops: Bool
    private let fadeFrames: Int

    /// The bits of the gain that is asked for.
    private let wanted: Atomic<UInt32>
    /// Never cleared.
    private let stopped = Atomic<Bool>(false)
    private let finished: Atomic<Bool>

    private var position = 0
    private var gain = 0.0
    private var target = 0.0
    /// How far the gain moves with each frame until it is at the target.
    private var step = 0.0

    /// Copies `samples`, so make the sound before it is needed. One that isn't finite becomes silence,
    /// and one beyond 1 becomes 1. Without samples, or with a rate that makes no sense, the sound is
    /// silent and finished from the start.
    init(samples: [Float], sampleRate: Double, level: DBFS, loops: Bool) throws {
        let gain = Levels.gain(of: try Levels.checked(level))
        let isUsable = sampleRate.isFinite && (1_000...1_000_000).contains(sampleRate)
        let longest = loops || !isUsable ? samples.count : Int(Self.longestPass * sampleRate)
        let pass = isUsable ? samples.prefix(longest) : []
        self.samples = .allocate(capacity: pass.count)
        _ = self.samples.initialize(from: pass.map { $0.isFinite ? min(max($0, -1), 1) : 0 })
        self.loops = loops
        fadeFrames = isUsable ? Int(Self.fade * sampleRate) - 1 : 1
        wanted = Atomic(gain.bitPattern)
        finished = Atomic(pass.isEmpty)
    }

    deinit { samples.deallocate() }

    /// Throws for a bad level, and then changes nothing. Has no effect after `stop`.
    func setLevel(_ level: DBFS) throws {
        let gain = Levels.gain(of: try Levels.checked(level))
        wanted.store(gain.bitPattern, ordering: .releasing)
    }

    /// Fades the sound out for good.
    func stop() { stopped.store(true, ordering: .releasing) }

    /// Whether the sound is over: from here on `render` gives only silence. After `stop` this takes until
    /// the fade is rendered.
    var isFinished: Bool { finished.load(ordering: .acquiring) }

    /// Overwrites `output` with the next frames.
    func render(into output: UnsafeMutableBufferPointer<Float>) {
        guard !finished.load(ordering: .relaxed) else {
            output.update(repeating: 0)
            return
        }
        let isStopped = stopped.load(ordering: .acquiring)
        aim(at: isStopped ? 0 : Double(Float(bitPattern: wanted.load(ordering: .acquiring))))

        // Local copies, because each use of a variable of the class costs a check.
        var (position, gain) = (position, gain)
        let (target, step, count) = (target, step, samples.count)
        for frame in output.indices {
            if gain != target {
                gain += step
                // At the target, or past it by a rounding error.
                if step > 0 ? gain >= target : gain <= target { gain = target }
            }
            guard position < count, !(isStopped && gain == 0) else {
                output[frame] = 0
                continue
            }
            output[frame] = samples[position] * Float(gain * endFade(at: position))
            position += 1
            if loops, position == count { position = 0 }
        }
        self.position = position
        self.gain = gain
        if position == count || (isStopped && gain == 0) {
            finished.store(true, ordering: .releasing)
        }
    }

    /// Starts a fade from the present gain if the target is new.
    private func aim(at new: Double) {
        guard new != target else { return }
        var next = (new - gain) / Double(fadeFrames)
        // Still falling to an earlier level: never fall slower than that, or a series of changes would
        // put it off.
        if gain > target, new < gain { next = min(next, step) }
        step = next
        target = new
    }

    /// 1, and down to 0 over the last frames of a sound that plays once.
    private func endFade(at position: Int) -> Double {
        guard !loops else { return 1 }
        return min(1, Double(samples.count - 1 - position) / Double(fadeFrames))
    }
}
