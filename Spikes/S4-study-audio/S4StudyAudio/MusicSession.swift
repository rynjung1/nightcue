import AVFoundation

/// The session, where S4 changes it itself: `PhoneAudio` never lowers other apps, and keeps its errors.
protocol MusicSession: Sendable {
    /// Whether other apps are lowered while the session is active.
    func setDucking(_ ducks: Bool) throws
    func setActive(_ isActive: Bool) throws
}

struct PhoneSession: MusicSession {
    func setDucking(_ ducks: Bool) throws {
        try AVAudioSession.sharedInstance().setCategory(
            .playback, mode: .default,
            options: ducks ? [.mixWithOthers, .duckOthers] : .mixWithOthers)
    }

    func setActive(_ isActive: Bool) throws {
        try AVAudioSession.sharedInstance().setActive(isActive)
    }
}
