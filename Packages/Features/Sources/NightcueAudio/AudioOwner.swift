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
/// the main thread. Notices don't wait for the queue: they silence the sound on their own thread.
final class AudioOwner: Sendable {
    /// A stop halts the engine after this long, in seconds, even if the fade was never rendered.
    private static let longestFade = 0.1

    private struct Sound {
        let id: Int
        /// Nil while the sound is still being made.
        var renderer: SoundRenderer?
        /// Where it plays. Nil until the session is active.
        var outputs: Set<AudioOutput>?
        var isLost = false
    }

    /// What a start remembers from the moment it was called. It holds until the start returns.
    private struct Ticket {
        let cancellations: Int
        let outputs: Set<AudioOutput>
    }

    private struct State {
        /// The hearing check or the night that has the audio.
        var claim: AudioClaim?
        var sound: Sound?
        /// Numbers for sounds and claims.
        var count = 0
        /// Grows with every loss, stop and claim. A start whose ticket is older must not be heard.
        var cancellations = 0
        /// The outputs at the latest start or notice.
        var outputs: Set<AudioOutput> = []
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
                state.count += 1
                state.claim = AudioClaim(use: use, id: state.count)
                return state.claim
            }
            guard let claim else { throw AudioRefusal.inUse }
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
            guard self.state.withLock({ $0.claim == nil }) else { throw AudioRefusal.inUse }
            // The session stays active for the next loop.
            self.end(deactivates: false)
            do {
                try self.begin(signature, level: level, ticket)
            } catch {
                self.state.withLock { $0.sound?.renderer }?.stop()
                self.end(waitsForFade: false)
                throw error
            }
        }
    }

    func stopStudy() async {
        cancelStudy()
        try? await run {
            guard self.state.withLock({ $0.claim == nil }) else { return }
            self.end()
        }
    }

    /// Silences the loop and cancels every start called so far, at once. Only before queueing: later it
    /// could hit a start that was called after the stop.
    private func cancelStudy() {
        state.withLock {
            $0.cancellations += 1
            if $0.claim == nil { $0.sound?.renderer?.stop() }
        }
    }

    private func takeTicket() -> Ticket {
        // Counted before the outputs are read, so that a loss in between is not missed.
        let cancellations = state.withLock { $0.cancellations }
        let outputs = hardware.outputs()
        state.withLock { $0.outputs = outputs }
        return Ticket(cancellations: cancellations, outputs: outputs)
    }

    private func begin(_ signature: SignatureID, level: DBFS, _ ticket: Ticket) throws {
        // On record before the hardware is touched, so that `end` cleans up.
        try state.withLock {
            $0.count += 1
            $0.sound = Sound(id: $0.count)
            guard $0.cancellations == ticket.cancellations else { throw AudioRefusal.cancelled }
        }
        let known = SignatureCatalog.subjects + [SignatureCatalog.control]
        guard known.contains(signature) else { throw AudioRefusal.unknownSound }
        let rate = try hardware.activate(.study)
        // Activating may move the sound between the phone's own outputs. Earbuds that are gone are a loss.
        let outputs = hardware.outputs()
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
        try check(ticket)
        try hardware.play { renderer.render(into: $0) }
        try check(ticket)
    }

    private func check(_ ticket: Ticket) throws {
        // Read again: a notice may have come before there was anything to compare with.
        let outputs = hardware.outputs()
        let isIntact = state.withLock { state in
            guard let sound = state.sound, state.cancellations == ticket.cancellations else {
                return false
            }
            return !sound.isLost && sound.outputs == outputs
        }
        guard isIntact else { throw AudioRefusal.cancelled }
    }

    /// Whether earbuds or another output outside the phone are gone. New ones are no loss before a sound
    /// starts: it simply starts on them.
    private static func isLoss(from old: Set<AudioOutput>, to new: Set<AudioOutput>) -> Bool {
        !old.subtracting(new).allSatisfy(\.isBuiltIn)
    }

    // MARK: Silence

    /// On the thread of the notice. The sound is silenced before this returns.
    private func handle(_ notice: AudioNotice) {
        let outputs = notice == .outputsMayHaveChanged ? hardware.outputs() : nil
        let lost: Int? = state.withLock { state in
            switch notice {
            case .interruptionEnded: return nil
            case .interruptionBegan, .engineHalted, .servicesReset: state.cancellations += 1
            case .outputsMayHaveChanged:
                let new = outputs ?? []
                if Self.isLoss(from: state.outputs, to: new) { state.cancellations += 1 }
                state.outputs = new
                // A sound that plays also stops for new ones. Without outputs of its own it doesn't yet.
                guard let own = state.sound?.outputs, own != new else { return nil }
            }
            guard let sound = state.sound, !sound.isLost else { return nil }
            state.sound?.isLost = true
            sound.renderer?.stop()
            return sound.id
        }
        guard let lost else { return }
        // Only an engine that still runs can render the fade.
        let waitsForFade = notice == .outputsMayHaveChanged
        queue.async { [self] in
            // A start that was running has cleaned up by itself, and one that waited may have followed.
            guard state.withLock({ $0.sound?.id == lost }) else { return }
            end(waitsForFade: waitsForFade)
        }
    }

    /// Ends the sound, if there is one: fade, halt, and let go of it. Only on `queue`.
    private func end(waitsForFade: Bool = true, deactivates: Bool = true) {
        // Held until the engine has halted, so that the audio thread never has the last reference.
        guard let sound = state.withLock({ $0.sound }) else {
            return
        }
        if let renderer = sound.renderer {
            renderer.stop()
            let start = ContinuousClock.now
            while waitsForFade, !renderer.isFinished,
                ContinuousClock.now - start < .seconds(Self.longestFade)
            {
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
