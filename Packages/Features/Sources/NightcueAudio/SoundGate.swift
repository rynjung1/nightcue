import Foundation
import Synchronization

/// Between an engine and its sound: digital silence unless it is open. It also notes when it was last
/// asked for sound.
///
/// A sound may have to begin by a certain time. If iOS froze the app in between, nothing of it is heard on
/// waking: until `keep` is called, every piece looks at the clock. A sound that is being heard when its time
/// is over fades out.
///
/// A sound with a longest standstill is over for good if the engine doesn't ask for it for longer than that, once it was
/// let out: whoever listened may have put the phone away.
///
/// `render` belongs to the audio thread: it doesn't allocate, lock, or call anything that may wait.
final class SoundGate: Sendable {
    private let renderer: SoundRenderer
    private static let isOver: UInt64 = 1
    /// A sound that wasn't asked for in so many seconds was interrupted, and doesn't come back for a fade.
    private static let longestBreak = 0.1

    private let isOpen = Atomic(false)
    /// In seconds. Nil for a sound that may go on after any time.
    private let longestStandstill: Double?
    /// When it was let out first. 0 if it never was.
    private let opened = Atomic<UInt64>(0)
    /// Never cleared.
    private let stoodStill = Atomic(false)
    /// From here on only silence comes. 0 once the sound may stay, and `isOver` once it came too late.
    private let latest: Atomic<UInt64>
    /// When the engine last asked for the open sound. 0 if it never did.
    private let lastRequest = Atomic<UInt64>(0)
    /// Whether a piece with more than digital silence in it was made, and whether the engine then came back
    /// for the next one. A signature begins with a few silent pieces.
    private let hasSounded = Atomic(false)
    private let wasTaken = Atomic(false)

    init(
        _ renderer: SoundRenderer, until end: ContinuousClock.Instant? = nil,
        longestStandstill: Double? = nil
    ) {
        self.renderer = renderer
        self.longestStandstill = longestStandstill
        // Read first, so that a break between the two readings makes it earlier and not later.
        let now = Self.now()
        let left = end.map { max(0, ContinuousClock.now.duration(to: $0) / .seconds(1)) }
        latest = Atomic(left.map { now + UInt64($0 * 1e9) } ?? 0)
    }

    /// The sound has begun, and no longer depends on the clock. Returns false if it was too late: either this
    /// or the end of the sound comes first, never both.
    func keep() -> Bool {
        guard !hasStoodStill else { return false }
        let latest = latest.load(ordering: .acquiring)
        guard latest > 0 else { return true }
        guard latest != Self.isOver, Self.now() < latest else { return false }
        return self.latest.compareExchange(
            expected: latest, desired: 0, ordering: .acquiringAndReleasing
        ).exchanged
    }

    /// Lets the sound out from now on. After `stop` nothing comes.
    func open() {
        _ = opened.compareExchange(expected: 0, desired: Self.now(), ordering: .relaxed)
        isOpen.store(true, ordering: .releasing)
    }

    /// Digital silence from the next piece on, without a fade.
    func close() { isOpen.store(false, ordering: .releasing) }

    /// The gain that was rendered last, before any stop.
    var lastGain: Double { renderer.lastGain }

    /// Whether a sound that rises has ended by itself.
    var hasRunOut: Bool { renderer.hasRunOut }

    /// Whether the engine came back after too long. From then on only silence comes.
    var hasStoodStill: Bool { stoodStill.load(ordering: .acquiring) }

    /// Fades the sound out for good.
    func stop() { renderer.stop() }

    /// Whether the engine has taken a piece of the sound that isn't silent.
    var isHeard: Bool { wasTaken.load(ordering: .acquiring) }

    /// Whether a stopped sound may still be on its way out, so that a halt would click.
    var isFading: Bool {
        isOpen.load(ordering: .acquiring) && lastRequest.load(ordering: .acquiring) > 0
            && !renderer.isFinished && !hasStoodStill
    }

    /// Whether the engine has asked for the sound in the last so many seconds.
    func wasRendered(within seconds: Double) -> Bool {
        Self.isRecent(lastRequest.load(ordering: .acquiring), at: Self.now(), within: seconds)
    }

    /// `last` is 0 if there was no request. One that seems to come after `now` counts as just made.
    static func isRecent(_ last: UInt64, at now: UInt64, within seconds: Double) -> Bool {
        guard last > 0 else { return false }
        return last >= now || Double(now - last) / 1e9 <= seconds
    }

    func render(into output: UnsafeMutableBufferPointer<Float>) {
        let now = Self.now()
        let latest = latest.load(ordering: .acquiring)
        var isLate = latest > 0 && now >= latest
        if isLate, latest != Self.isOver {
            // Unless `keep` was quicker.
            isLate =
                self.latest.compareExchange(
                    expected: latest, desired: Self.isOver, ordering: .acquiringAndReleasing
                ).exchanged
        }
        let last = lastRequest.load(ordering: .relaxed)
        let mayFade =
            hasSounded.load(ordering: .relaxed)
            && Self.isRecent(last, at: now, within: Self.longestBreak)
        let isOpen = isOpen.load(ordering: .acquiring)
        if isOpen, let longestStandstill {
            let before = max(last, opened.load(ordering: .relaxed))
            if !Self.isRecent(before, at: now, within: longestStandstill) {
                stoodStill.store(true, ordering: .releasing)
            }
        }
        guard isOpen, !isLate || mayFade, !stoodStill.load(ordering: .relaxed) else {
            output.update(repeating: 0)
            return
        }
        if isLate { renderer.stop() }
        lastRequest.store(now, ordering: .releasing)
        let hadSounded = hasSounded.load(ordering: .relaxed)
        if hadSounded { wasTaken.store(true, ordering: .releasing) }
        renderer.render(into: output)
        if !hadSounded, output.contains(where: { $0 != 0 }) {
            hasSounded.store(true, ordering: .relaxed)
        }
    }

    /// In nanoseconds, on a clock that never jumps and goes on while the phone sleeps, like
    /// `ContinuousClock`.
    private static func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }
}
