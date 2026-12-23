import Foundation
import NightcueCore
import Synchronization

/// Why a sound didn't start, or a claim was refused.
enum AudioRefusal: Error, Equatable {
    /// A hearing check or a night has the audio, or the use can't be claimed.
    case inUse
    case unknownSound
    /// The output changed, or something took the audio, while the sound was starting.
    case lost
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

    private struct State {
        /// The hearing check or the night that has the audio.
        var claim: AudioUse?
        var sound: Sound?
        var count = 0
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
    func claim(_ use: AudioUse) async throws {
        guard use != .study else { throw AudioRefusal.inUse }
        silenceStudy()
        try await run {
            let isFree = self.state.withLock { state in
                guard state.claim == nil else { return false }
                state.claim = use
                return true
            }
            guard isFree else { throw AudioRefusal.inUse }
            self.end()
        }
    }

    /// Gives the audio back. Starts nothing. Does nothing if another use has it.
    func release(_ use: AudioUse) async {
        try? await run {
            self.state.withLock { if $0.claim == use { $0.claim = nil } }
        }
    }

    // MARK: The study sound

    /// Loops a signature in place of any that plays. If it throws, nothing plays.
    func startStudy(_ signature: SignatureID, level: DBFS) async throws {
        try await run {
            guard self.state.withLock({ $0.claim == nil }) else { throw AudioRefusal.inUse }
            // The session stays active for the next loop.
            self.end(deactivates: false)
            do {
                try self.begin(signature, level: level)
            } catch {
                self.state.withLock { $0.sound?.renderer }?.stop()
                self.end(waitsForFade: false)
                throw error
            }
        }
    }

    func stopStudy() async {
        silenceStudy()
        try? await run {
            guard self.state.withLock({ $0.claim == nil }) else { return }
            self.end()
        }
    }

    /// At once, also while the queue is busy starting the loop. Only before queueing: later it could hit a
    /// loop that was started after the call.
    private func silenceStudy() {
        state.withLock { if $0.claim == nil { $0.sound?.renderer?.stop() } }
    }

    private func begin(_ signature: SignatureID, level: DBFS) throws {
        // On record before the hardware is touched: from here on every loss counts, and `end` cleans up.
        let before = hardware.outputs()
        state.withLock {
            $0.count += 1
            $0.sound = Sound(id: $0.count)
        }
        let known = SignatureCatalog.subjects + [SignatureCatalog.control]
        guard known.contains(signature) else { throw AudioRefusal.unknownSound }
        let rate = try hardware.activate(.study)
        // Activating may move the sound between the phone's own outputs. Earbuds that are gone are a loss.
        let outputs = hardware.outputs()
        guard before.subtracting(outputs).allSatisfy(\.isBuiltIn) else { throw AudioRefusal.lost }
        guard let samples = SignatureCatalog.samples(for: signature, sampleRate: rate) else {
            throw AudioRefusal.unknownSound
        }
        let renderer = try SoundRenderer(
            samples: samples, sampleRate: rate, level: level, loops: true)
        state.withLock {
            $0.sound?.renderer = renderer
            $0.sound?.outputs = outputs
        }
        try checkNothingIsLost()
        try hardware.play { renderer.render(into: $0) }
        try checkNothingIsLost()
    }

    private func checkNothingIsLost() throws {
        // Read again: a notice may have come before there was anything to compare with.
        let outputs = hardware.outputs()
        let isIntact = state.withLock { state in
            guard let sound = state.sound else { return false }
            return !sound.isLost && sound.outputs == outputs
        }
        guard isIntact else { throw AudioRefusal.lost }
    }

    // MARK: Silence

    /// On the thread of the notice. The sound is silenced before this returns.
    private func handle(_ notice: AudioNotice) {
        let outputs = notice == .outputsMayHaveChanged ? hardware.outputs() : nil
        let lost: Int? = state.withLock { state in
            guard let sound = state.sound, !sound.isLost else { return nil }
            switch notice {
            case .interruptionEnded: return nil
            case .outputsMayHaveChanged:
                // Without outputs of its own the sound is still starting. `begin` compares them later.
                guard let own = sound.outputs, own != outputs else { return nil }
            case .interruptionBegan, .engineHalted, .servicesReset: break
            }
            state.sound?.isLost = true
            sound.renderer?.stop()
            return sound.id
        }
        guard let lost else { return }
        // Only an engine that still runs can render the fade.
        let waitsForFade = notice == .outputsMayHaveChanged
        queue.async { [self] in
            // A start that was running has cleaned up by itself, and another may have followed.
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

    private func run(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            queue.async { done.resume(with: Result { try work() }) }
        }
    }
}
