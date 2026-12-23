import Foundation
import NightcueCore
import Synchronization

/// Why a sound didn't start, or a claim was refused.
enum AudioRefusal: Error, Equatable {
    /// A hearing check or a night has the audio, or the use can't be claimed.
    case inUse
    case unknownSound
    /// After the call of `start`, an output was lost, something took the audio, or somebody stopped the
    /// sound.
    case cancelled
}

/// Who has the audio. Only the claim that is in force can give it back.
struct AudioClaim: Sendable {
    let use: AudioUse
    fileprivate let id: Int
}

/// Owns all audio: who may use it, what plays, and when that must stop.
///
/// Every start, stop, claim and release is one block on `queue`, so they run one after another and never on
/// the main thread. What must take effect at once doesn't wait for the queue: a notice, a stop and a claim
/// silence the sound on their own thread, and cancel every start that was called before them. The block that
/// follows only cleans up, and only what is over.
final class AudioOwner: Sendable {
    /// A stop halts the engine after this long, in seconds, even if the fade was never rendered.
    private static let longestFade = 0.1

    /// What a start remembers from the moment it was called.
    private struct Ticket {
        /// How many cancellations there were. With one more, the start must not be heard.
        let number: Int
        let outputs: Set<AudioOutput>
    }

    private struct Sound {
        /// The number of its start's ticket.
        let ticket: Int
        /// Nil while the sound is still being made.
        var renderer: SoundRenderer?
        /// Where it plays. Nil until the session is active.
        var outputs: Set<AudioOutput>?
        var isLost = false
        /// Whether an engine renders it, so that a fade can end.
        var isRendered = false
        /// Whether something stopped the engine, or took the audio away from it.
        var hasLostItsEngine = false
    }

    private struct State {
        /// The hearing check or the night that has the audio.
        var claim: AudioClaim?
        var claims = 0
        var sound: Sound?
        /// Starts that were called and haven't returned.
        var starts = 0
        /// Grows with every loss, stop and claim.
        var cancellations = 0
        /// The outputs as last seen by a start or a notice.
        var outputs: Set<AudioOutput> = []

        /// Whether the sound was silenced for good, and only waits to be cleaned up.
        var isSoundOver: Bool {
            guard let sound else { return false }
            return sound.isLost || sound.ticket < cancellations
        }

        mutating func loseSound() {
            sound?.isLost = true
            sound?.renderer?.stop()
        }

        /// Takes note of the outputs, whether a notice or a start has read them: iOS moves the sound before
        /// it says so. Returns whether the sound was lost by it.
        mutating func see(_ new: Set<AudioOutput>) -> Bool {
            let own = isSoundOver ? nil : sound?.outputs
            // If nothing plays or is about to, earbuds may come and go.
            let isLoss =
                (sound != nil || starts > 0)
                && AudioOwner.isLoss(from: outputs.union(own ?? []), to: new)
            if isLoss { cancellations += 1 }
            outputs = new
            // A sound that plays also stops for new outputs. One that is cancelled must never play on.
            guard sound != nil, isLoss || (own != nil && own != new) else { return false }
            loseSound()
            return true
        }
    }

    private let hardware: any AudioHardware
    private let queue = DispatchQueue(label: "nightcue.audio", qos: .userInitiated)
    /// Never held during a call to the hardware, which may send a notice from inside it.
    private let state = Mutex(State())

    init(hardware: any AudioHardware) {
        self.hardware = hardware
        hardware.observe { [weak self] in self?.handle($0) }
    }

    deinit {
        let sound = state.withLock { $0.sound }
        guard let sound else { return }
        sound.renderer?.stop()
        queue.async { [hardware] in
            hardware.halt()
            hardware.deactivate()
        }
    }

    // MARK: Who has the audio

    /// Takes the audio for a hearing check or a night, and ends the study sound first. Throws if either
    /// has it already.
    func claim(_ use: AudioUse) async throws -> AudioClaim {
        guard use != .study else { throw AudioRefusal.inUse }
        cancelStudy()
        return try await run {
            let claim: AudioClaim? = self.state.withLock { state in
                guard state.claim == nil else { return nil }
                state.claims += 1
                state.claim = AudioClaim(use: use, id: state.claims)
                return state.claim
            }
            guard let claim else { throw AudioRefusal.inUse }
            // Also a loop that was started after the call: from here on the audio is taken.
            self.end()
            return claim
        }
    }

    /// Gives the audio back. Starts nothing. Does nothing if the claim is no longer in force.
    func release(_ claim: AudioClaim) async {
        try? await run {
            self.state.withLock { if $0.claim?.id == claim.id { $0.claim = nil } }
        }
    }

    // MARK: The study sound

    /// Loops a signature in place of any that plays. If it throws, nothing plays. A loss, a stop or a claim
    /// from the call on makes it throw, also while it waits for its turn.
    func startStudy(_ signature: SignatureID, level: DBFS) async throws {
        let ticket = takeTicket()
        try await run {
            defer { self.state.withLock { $0.starts -= 1 } }
            guard self.state.withLock({ $0.claim == nil }) else { throw AudioRefusal.inUse }
            guard self.state.withLock({ $0.cancellations == ticket.number }) else {
                // A loop that was started later may play by now. It stays.
                self.endIfOver()
                throw AudioRefusal.cancelled
            }
            // The session stays active for the next loop.
            self.end(deactivates: false)
            do {
                try self.begin(signature, level: level, ticket)
            } catch {
                self.end()
                throw error
            }
        }
    }

    func stopStudy() async {
        cancelStudy()
        // Not a loop that was started after the call.
        try? await run { self.endIfOver() }
    }

    /// Silences the loop and cancels every start called so far, at once.
    private func cancelStudy() {
        state.withLock {
            $0.cancellations += 1
            if $0.claim == nil { $0.sound?.renderer?.stop() }
        }
    }

    private func takeTicket() -> Ticket {
        // Counted before the outputs are read, so that a loss that shows only there cancels this start too.
        let number = state.withLock { $0.cancellations }
        let outputs = hardware.outputs()
        let isLost = state.withLock { state in
            let isLost = state.see(outputs)
            state.starts += 1
            return isLost
        }
        if isLost { queue.async { [self] in endIfOver() } }
        return Ticket(number: number, outputs: outputs)
    }

    private func begin(_ signature: SignatureID, level: DBFS, _ ticket: Ticket) throws {
        // On record before the hardware is touched, so that `end` cleans up.
        state.withLock { $0.sound = Sound(ticket: ticket.number) }
        let known = SignatureCatalog.subjects + [SignatureCatalog.control]
        guard known.contains(signature) else { throw AudioRefusal.unknownSound }
        guard state.withLock({ !$0.isSoundOver }) else { throw AudioRefusal.cancelled }
        let rate = try hardware.activate(.study)
        // Activating may move the sound between the phone's own outputs. Earbuds that are gone are a loss.
        let outputs = hardware.outputs()
        _ = state.withLock { $0.see(outputs) }
        guard !Self.isLoss(from: ticket.outputs, to: outputs) else { throw AudioRefusal.cancelled }
        guard let samples = SignatureCatalog.samples(for: signature, sampleRate: rate) else {
            throw AudioRefusal.unknownSound
        }
        let renderer = try SoundRenderer(
            samples: samples, sampleRate: rate, level: level, loops: true)
        state.withLock {
            $0.sound?.renderer = renderer
            $0.sound?.outputs = outputs
        }
        // From here on a stop also finds the renderer, so nothing that comes after this check is heard.
        try checkSound()
        try hardware.play { renderer.render(into: $0) }
        state.withLock { $0.sound?.isRendered = true }
        try checkSound()
    }

    private func checkSound() throws {
        // Read again: a notice may have come before there was anything to compare with.
        let outputs = hardware.outputs()
        let isFine = state.withLock { !$0.isSoundOver && $0.sound?.outputs == outputs }
        guard isFine else { throw AudioRefusal.cancelled }
    }

    /// Whether earbuds or another output outside the phone are gone. New ones are no loss before a sound
    /// starts: it simply starts on them.
    private static func isLoss(from old: Set<AudioOutput>, to new: Set<AudioOutput>) -> Bool {
        !old.subtracting(new).allSatisfy(\.isBuiltIn)
    }

    // MARK: Silence

    /// On the thread of the notice. The sound is silenced before this returns.
    private func handle(_ notice: AudioNotice) {
        switch notice {
        case .interruptionEnded: return
        case .interruptionBegan, .engineHalted, .servicesReset:
            state.withLock {
                $0.cancellations += 1
                $0.sound?.hasLostItsEngine = true
                $0.loseSound()
            }
        case .outputsMayHaveChanged:
            let outputs = hardware.outputs()
            guard state.withLock({ $0.see(outputs) }) else { return }
        }
        queue.async { [self] in endIfOver() }
    }

    /// The clean-up after a stop or a loss. Only on `queue`. By its turn another loop may play.
    private func endIfOver() {
        if state.withLock({ $0.isSoundOver }) { end() }
    }

    /// Ends the sound, if there is one: fade, halt, and let go of it. Only on `queue`.
    private func end(deactivates: Bool = true) {
        // Held until the engine has halted, so that the audio thread never has the last reference.
        guard let sound = state.withLock({ $0.sound }) else { return }
        sound.renderer?.stop()
        if let renderer = sound.renderer, sound.isRendered, !sound.hasLostItsEngine {
            let start = ContinuousClock.now
            while !renderer.isFinished, ContinuousClock.now - start < .seconds(Self.longestFade) {
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
        hardware.halt()
        if deactivates { hardware.deactivate() }
        state.withLock { $0.sound = nil }
    }

    private func run<Value: Sendable>(
        _ work: @escaping @Sendable () throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try work() }) }
        }
    }
}
