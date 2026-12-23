import Foundation
import Synchronization

/// A signature, ready to be rendered once.
struct Sound: Sendable {
    let renderer: SoundRenderer
    /// How long one pass of it is.
    let frames: Int
}

/// What the engine renders: digital silence, and a sound only while one is open.
final class Voice: Sendable {
    /// `@unchecked Sendable`: `renderer` and `left` are set before the slot is current, and never by another
    /// thread after that. From then on only the audio thread uses `left`.
    private final class Slot: @unchecked Sendable {
        var renderer: SoundRenderer?
        /// Frames until the end of the pass. Nil if it goes on.
        var left: Int?
        let isOver = Atomic(false)
    }

    private let end: Double
    private let now: @Sendable () -> Double
    /// A new one for each sound, so that nothing changes under the audio thread.
    private let slots = (0..<16).map { _ in Slot() }
    private let current = Atomic(-1)
    private let isMuted = Atomic(false)
    private let lastAsked = Atomic((-Double.infinity).bitPattern)

    /// Silent from `end` on, by the clock and not by a timer: the app may have slept.
    init(end: Double, now: @escaping @Sendable () -> Double) {
        self.end = end
        self.now = now
    }

    /// When the engine last asked for sound.
    var askedAt: Double { Double(bitPattern: lastAsked.load(ordering: .relaxed)) }

    private var slot: Slot? {
        let index = current.load(ordering: .acquiring)
        return index < 0 ? nil : slots[index]
    }

    var isSilent: Bool {
        guard let slot, !isMuted.load(ordering: .acquiring) else { return true }
        return slot.isOver.load(ordering: .acquiring) || slot.renderer?.isFinished != false
    }

    /// In place of a sound that is over. One call at a time.
    func open(_ sound: Sound, once: Bool) {
        let next = current.load(ordering: .relaxed) + 1
        guard next < slots.count else { return }
        slots[next].renderer = sound.renderer
        slots[next].left = once ? sound.frames : nil
        current.store(next, ordering: .releasing)
    }

    /// Exact zeros from the next buffer on, for good. Without a fade, which could be heard elsewhere.
    func mute() { isMuted.store(true, ordering: .releasing) }

    /// Only for a stop in the same headphones.
    func fadeOut() {
        guard let slot else { return mute() }
        slot.renderer?.stop()
    }

    func render(into output: UnsafeMutableBufferPointer<Float>) {
        let time = now()
        lastAsked.store(time.bitPattern, ordering: .relaxed)
        guard !isMuted.load(ordering: .acquiring), time < end, let slot,
            !slot.isOver.load(ordering: .relaxed), let renderer = slot.renderer
        else { return output.update(repeating: 0) }
        if time > end - 0.2 { renderer.stop() }
        renderer.render(into: output)
        guard let left = slot.left else { return }
        // The loop would begin again. A signature starts and ends in silence, so this cut can't be heard.
        for frame in min(left, output.count)..<output.count { output[frame] = 0 }
        slot.left = max(0, left - output.count)
        if left <= output.count { slot.isOver.store(true, ordering: .releasing) }
    }
}
