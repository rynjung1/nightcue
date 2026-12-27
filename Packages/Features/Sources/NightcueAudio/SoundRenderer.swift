import Foundation
import NightcueCore
import Synchronization

/// Plays one sound at a level, sample by sample. The only place where a level becomes sound.
///
/// `setLevel`, `stop` and what it tells about itself may be used from any thread. `render` belongs to one thread, the
/// audio thread: it doesn't allocate, lock, or call anything that may wait.
///
/// `@unchecked Sendable`: other threads touch only the atomics. `samples` and `isLoud` never change, and the
/// variables are used by `render` alone.
final class SoundRenderer: @unchecked Sendable {
    /// Every change of level takes this long at most, in seconds of rendered sound.
    static let fade = 0.01
    /// A sound that doesn't loop ends by then.
    static let longestPass = 5.0

    private let samples: UnsafeMutableBufferPointer<Float>
    private let loops: Bool
    private let fadeFrames: Int

    /// Of a sound that rises: where it may, or empty for any other. All factors apply to the gain.
    private let isLoud: UnsafeMutableBufferPointer<Bool>
    private let fastStep: Double
    private let slowStep: Double
    private let slowLift: Double
    private let topLift: Double
    private let longestTop: Int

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
    /// How far a sound that rises has risen, and for how many frames it has been at the top.
    private var lift = 1.0
    private var topFrames = 0
    /// Whether anything was rendered before a stop. Only for the audio thread.
    private(set) var hasBegun = false

    /// The bits of the gain that was rendered last, before a stop.
    private let rendered = Atomic<UInt32>(0)
    private let ranOut = Atomic(false)

    /// Whether a sample rate makes sense. Not a number doesn't.
    static func isUsable(_ sampleRate: Double) -> Bool {
        (1_000...1_000_000).contains(sampleRate)
    }

    /// Copies `samples`, so make the sound before it is needed. One that isn't finite becomes silence,
    /// and one beyond 1 becomes 1. Without samples, or with a rate that makes no sense, the sound is
    /// silent and finished from the start.
    ///
    /// With a `rise` it gets louder from `level` on, and fades out by itself after a while at the top.
    init(
        samples: [Float], sampleRate: Double, level: DBFS, loops: Bool, rise: SoundRise? = nil
    ) throws {
        let gain = Levels.gain(of: try Levels.checked(level))
        let isUsable = Self.isUsable(sampleRate)
        let longest = loops || !isUsable ? samples.count : Int(Self.longestPass * sampleRate)
        let pass = isUsable ? samples.prefix(longest) : []
        self.samples = .allocate(capacity: pass.count)
        _ = self.samples.initialize(from: pass.map { $0.isFinite ? min(max($0, -1), 1) : 0 })
        self.loops = loops
        fadeFrames = isUsable ? Int(Self.fade * sampleRate) - 1 : 1
        wanted = Atomic(gain.bitPattern)
        finished = Atomic(pass.isEmpty)

        let start = Double(gain)
        let sound = self.samples
        let loud =
            rise.map { _ in SoundRise.loudParts(of: Array(sound), sampleRate: sampleRate) }
            ?? []
        isLoud = .allocate(capacity: loud.count)
        _ = isLoud.initialize(from: loud)
        let step = { (speed: Double) in isUsable ? pow(10, speed / 20 / sampleRate) : 1 }
        fastStep = step(SoundRise.fast)
        slowStep = step(SoundRise.slow)
        // Never below where it starts.
        let lift = { (level: DBFS?) in
            max(1, start > 0 ? Double(Levels.gain(of: level ?? DBFS(value: 0))) / start : 1)
        }
        slowLift = lift(rise?.slowFrom)
        topLift = lift(rise?.top)
        longestTop = isUsable ? Int(SoundRise.longestTop * sampleRate) : 0
    }

    deinit {
        samples.deallocate()
        isLoud.deallocate()
    }

    /// The gain at the end of the last piece that was rendered before any stop. 0 before the first.
    var lastGain: Double { Double(Float(bitPattern: rendered.load(ordering: .acquiring))) }

    /// Whether a sound that rises has begun to end by itself.
    var hasRunOut: Bool { ranOut.load(ordering: .acquiring) }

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

    /// Overwrites `output` with the next frames. The gain goes no higher than `limit`, and falls to a lower one like
    /// to any other level.
    func render(into output: UnsafeMutableBufferPointer<Float>, atMost limit: Float = 1) {
        guard !finished.load(ordering: .relaxed) else {
            output.update(repeating: 0)
            return
        }
        let isStopped = stopped.load(ordering: .acquiring)
        if !isStopped { hasBegun = true }
        let wanted = Float(bitPattern: wanted.load(ordering: .acquiring))
        aim(at: isStopped ? 0 : Double(min(wanted, limit)))

        // Local copies, because each use of a variable of the class costs a check.
        var (position, gain, lift, topFrames) = (position, gain, lift, topFrames)
        let rises = !isLoud.isEmpty && !isStopped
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
            if rises, gain == target {
                if lift >= topLift {
                    topFrames += 1
                } else if isLoud[position] {
                    lift = min(topLift, lift * (lift < slowLift ? fastStep : slowStep))
                }
            }
            output[frame] = samples[position] * Float(gain * lift * endFade(at: position))
            position += 1
            if loops, position == count { position = 0 }
        }
        self.position = position
        self.gain = gain
        self.lift = lift
        self.topFrames = topFrames
        if !isStopped {
            rendered.store(Float(gain * lift).bitPattern, ordering: .releasing)
        }
        if rises, topFrames >= longestTop {
            ranOut.store(true, ordering: .releasing)
            stop()
        }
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
