import NightcueCore

/// The sound of a night: pink noise, and cues that are never louder than the ceiling. Not yet the whole
/// `NightAudioEngine`: it doesn't listen, and tells nothing about what happens.
///
/// After any disturbance the night stays silent until it ends.
final class NightPlayer: Sendable {
    private let owner: AudioOwner

    init(owner: AudioOwner) { self.owner = owner }

    /// Ends the study sound and a hearing check, and returns once the noise is being rendered. Throws after 4.5 s at the
    /// latest. If it throws, nothing plays, except a night that was in progress already.
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        try await owner.startNight(noiseLevel: noiseLevel, ceiling: ceiling)
    }

    /// Returns once the cue has begun. If it throws, the cue is never heard.
    func play(signature: SignatureID, level: DBFS) async throws {
        try await owner.playCue(signature, level: level)
    }

    /// Returns the new ceiling.
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        try owner.lowerCeiling(byDecibels: decibels)
    }

    func stopCues() async { owner.stopCues() }

    func endNight() async { await owner.endNight() }
}
