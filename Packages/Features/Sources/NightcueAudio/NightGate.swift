import Synchronization

/// Between the engine and the sound of one night: digital silence until it is open. It also notes when the engine asked
/// for sound.
///
/// The noise has to begin by a certain time. If iOS froze the app in between, nothing is heard on waking: until `keep` is
/// called, every piece looks at the clock. If the engine stood still for too long, nobody knows where the sound would come
/// out by now: the noise is over for good, and so is every cue that was handed over before. Later cues may sound.
///
/// `render` belongs to the audio thread: it doesn't allocate, free memory, lock, or call anything that may wait.
final class NightGate: Sendable {
    let sound: NightSound
    let sampleRate: Double
    /// Both in seconds. A sound that wasn't asked for in the shorter one doesn't come back for a fade.
    private let longestStandstill: Double
    private static let longestBreak = 0.1

    private let isOpen = Atomic(false)
    /// From here on only silence comes. 0 once the sound may stay.
    private let latest: Atomic<UInt64>
    /// When the engine last asked. 0 if it never did.
    private let lastRequest = Atomic<UInt64>(0)
    /// How many pieces it has got since the gate was opened.
    private let pieces = Atomic(0)
    private let isStopped = Atomic(false)
    /// Never cleared.
    private let stoodStill = Atomic(false)
    private let framesAfterStop = Atomic(0)

    init(
        _ sound: NightSound, sampleRate: Double, until end: ContinuousClock.Instant,
        longestStandstill: Double
    ) {
        self.sound = sound
        self.sampleRate = sampleRate
        self.longestStandstill = longestStandstill
        // Read first, so that a break between the two readings makes it earlier and not later.
        let now = SoundGate.now()
        latest = Atomic(
            now + UInt64(max(0, ContinuousClock.now.duration(to: end) / .seconds(1)) * 1e9))
    }

    func open() { isOpen.store(true, ordering: .releasing) }

    /// The night has begun, and no longer depends on the clock. Returns false if it is too late.
    func keep() -> Bool {
        let latest = latest.load(ordering: .acquiring)
        guard latest > 0 else { return true }
        guard SoundGate.now() < latest else { return false }
        self.latest.store(0, ordering: .releasing)
        return true
    }

    /// Fades everything out for good.
    func stop() {
        sound.stopCues()
        sound.stopNoise()
        isStopped.store(true, ordering: .releasing)
    }

    /// Whether the engine has taken a piece and come back for the next one.
    var isTaken: Bool { pieces.load(ordering: .acquiring) > 1 }

    /// Whether the engine came back after too long, and the noise is over for good. Known before `isTaken` counts that piece.
    var isCutOff: Bool { stoodStill.load(ordering: .acquiring) }

    /// Whether a stopped sound may still be on its way out, so that a halt would click.
    var isFading: Bool {
        isOpen.load(ordering: .acquiring)
            && SoundGate.isRecent(
                lastRequest.load(ordering: .acquiring), at: SoundGate.now(),
                within: Self.longestBreak)
            && Double(framesAfterStop.load(ordering: .acquiring)) < SoundRenderer.fade * sampleRate
    }

    func render(into output: UnsafeMutableBufferPointer<Float>) {
        let now = SoundGate.now()
        let last = lastRequest.load(ordering: .relaxed)
        lastRequest.store(now, ordering: .releasing)
        if last > 0, !SoundGate.isRecent(last, at: now, within: longestStandstill) {
            sound.cutOff()
            stoodStill.store(true, ordering: .releasing)
        }
        let latest = latest.load(ordering: .acquiring)
        guard isOpen.load(ordering: .acquiring), latest == 0 || now < latest else {
            output.update(repeating: 0)
            return
        }
        // Before the sound looks whether it was stopped.
        let isStopped = isStopped.load(ordering: .acquiring)
        sound.render(into: output)
        if isStopped { framesAfterStop.add(output.count, ordering: .releasing) }
        pieces.add(1, ordering: .releasing)
    }
}
