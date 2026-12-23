import Foundation
import Synchronization

/// What the engine renders: digital silence, and the sound only while it is open.
///
/// `@unchecked Sendable`: `renderer` is set once, before the voice opens. The rest is atomic.
final class Voice: @unchecked Sendable {
    private let end: Double
    private let now: @Sendable () -> Double
    private var renderer: SoundRenderer?
    private let isOpen = Atomic(false)
    private let isMuted = Atomic(false)
    private let lastAsked = Atomic((-Double.infinity).bitPattern)

    /// Silent from `end` on, by the clock and not by a timer: the app may have slept.
    init(end: Double, now: @escaping @Sendable () -> Double) {
        self.end = end
        self.now = now
    }

    /// When the engine last asked for sound.
    var askedAt: Double { Double(bitPattern: lastAsked.load(ordering: .relaxed)) }
    var isSilent: Bool {
        !isOpen.load(ordering: .acquiring) || isMuted.load(ordering: .acquiring)
            || renderer?.isFinished != false
    }

    /// Only once.
    func open(_ renderer: SoundRenderer) {
        guard !isOpen.load(ordering: .acquiring) else { return }
        self.renderer = renderer
        isOpen.store(true, ordering: .releasing)
    }

    /// Exact zeros from the next buffer on, for good. Without a fade, which could be heard elsewhere.
    func mute() { isMuted.store(true, ordering: .releasing) }

    /// Only for a stop in the same headphones.
    func fadeOut() {
        guard isOpen.load(ordering: .acquiring) else { return mute() }
        renderer?.stop()
    }

    func render(into output: UnsafeMutableBufferPointer<Float>) {
        let time = now()
        lastAsked.store(time.bitPattern, ordering: .relaxed)
        guard isOpen.load(ordering: .acquiring), !isMuted.load(ordering: .acquiring), time < end,
            let renderer
        else { return output.update(repeating: 0) }
        if time > end - 0.2 { renderer.stop() }
        renderer.render(into: output)
    }
}
