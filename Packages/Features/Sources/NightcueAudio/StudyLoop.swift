import NightcueCore

/// Loops a signature softly while studying, on top of whatever other apps play.
final class StudyLoop: StudySoundPlayer {
    /// First guesses. Ryan's ears decide on the iPhone.
    static let levelOverMusic = DBFS(value: -14)
    static let levelAlone = DBFS(value: -26)

    private let owner: AudioOwner

    init(owner: AudioOwner) { self.owner = owner }

    /// Throws, and then plays nothing, also while a hearing check or a night has the audio.
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        let level =
            switch mode {
            case .overMusic: Self.levelOverMusic
            case .alone: Self.levelAlone
            }
        try await owner.startStudy(signature, level: level)
    }

    func stop() async { await owner.stopStudy() }
}
