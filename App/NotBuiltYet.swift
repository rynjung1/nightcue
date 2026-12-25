import Foundation
import NightcueCore

/// Stands in for the sound and the sensing until they exist. It plays nothing, hears nothing, and never says otherwise:
/// whatever would make a sound throws. A study session without a sound is still recorded.
struct NotBuiltYet: NightAudioEngine, HearingCheck, StudySoundPlayer, SleepSignalSource {
    /// This part of Nightcue doesn't exist yet.
    struct Failure: Error, Equatable {}

    // MARK: The night

    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        throw Failure()
    }
    func play(signature: SignatureID, level: DBFS) async throws { throw Failure() }
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS { throw Failure() }
    func stopCues() async {}
    func endNight() async {}
    func events() -> AsyncStream<AudioEvent> { AsyncStream { $0.finish() } }
    func micLevels() -> AsyncStream<MicLevelSample> { AsyncStream { $0.finish() } }

    // MARK: The hearing check

    func begin(signature: SignatureID, source: SoundSource) async throws { throw Failure() }
    func heard() async throws -> DBFS { throw Failure() }
    func cancel() async {}

    // MARK: The study sound

    func start(signature: SignatureID, mode: ListeningMode) async throws { throw Failure() }
    func stop() async {}
    var isPlaying: Bool { get async { false } }

    // MARK: Sleep

    func estimates(
        mic: AsyncStream<MicLevelSample>, lightsOut: Date
    ) -> AsyncStream<SleepEstimate> {
        AsyncStream { $0.finish() }
    }
}
