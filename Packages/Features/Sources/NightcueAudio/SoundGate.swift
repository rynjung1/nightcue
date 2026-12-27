import Foundation
import Synchronization

/// Between an engine and its sound: digital silence unless it is open. It also notes when it was last
/// asked for sound.
///
/// `render` belongs to the audio thread: it doesn't allocate, lock, or call anything that may wait.
final class SoundGate: Sendable {
    private let renderer: SoundRenderer
    private let isOpen = Atomic(false)
    /// When the engine last asked for the open sound. 0 if it never did.
    private let lastRequest = Atomic<UInt64>(0)
    /// Whether a piece with more than digital silence in it was made, and whether the engine then came back
    /// for the next one. A signature begins with a few silent pieces.
    private let hasSounded = Atomic(false)
    private let wasTaken = Atomic(false)

    init(_ renderer: SoundRenderer) { self.renderer = renderer }

    /// Lets the sound out from now on. After `stop` nothing comes.
    func open() { isOpen.store(true, ordering: .releasing) }

    /// Digital silence from the next piece on, without a fade.
    func close() { isOpen.store(false, ordering: .releasing) }

    /// The gain that was rendered last, before any stop.
    var lastGain: Double { renderer.lastGain }

    /// Whether a sound that rises has ended by itself.
    var hasRunOut: Bool { renderer.hasRunOut }

    /// Fades the sound out for good.
    func stop() { renderer.stop() }

    /// Whether the engine has taken a piece of the sound that isn't silent.
    var isHeard: Bool { wasTaken.load(ordering: .acquiring) }

    /// Whether a stopped sound may still be on its way out, so that a halt would click.
    var isFading: Bool {
        isOpen.load(ordering: .acquiring) && lastRequest.load(ordering: .acquiring) > 0
            && !renderer.isFinished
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
        guard isOpen.load(ordering: .acquiring) else {
            output.update(repeating: 0)
            return
        }
        lastRequest.store(Self.now(), ordering: .releasing)
        let hadSounded = hasSounded.load(ordering: .relaxed)
        if hadSounded { wasTaken.store(true, ordering: .releasing) }
        renderer.render(into: output)
        if !hadSounded, output.contains(where: { $0 != 0 }) {
            hasSounded.store(true, ordering: .relaxed)
        }
    }

    /// In nanoseconds, on a clock that never jumps.
    private static func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }
}
