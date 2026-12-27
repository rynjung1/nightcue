import NightcueCore

/// Loops a signature softly while studying, on top of whatever other apps play.
final class StudyLoop: StudySoundPlayer {
    /// The first level that was clearly heard over music on the iPhone (D14).
    static let levelOverMusic = DBFS(value: -5)
    /// A first guess. Ryan's ears decide on the iPhone.
    static let levelAlone = DBFS(value: -26)

    private let owner: AudioOwner

    init(owner: AudioOwner) { self.owner = owner }

    /// Returns once the loop is being rendered. Waits up to 3 s for headphones. Throws, and then plays
    /// nothing, without headphones, and while a hearing check or a night has the audio. From then on the
    /// loop follows by itself a move to wired headphones, or to others of the same kind as its own.
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        let level =
            switch mode {
            case .overMusic: Self.levelOverMusic
            case .alone: Self.levelAlone
            }
        try await owner.startStudy(signature, level: level)
    }

    func stop() async { await owner.stopStudy() }

    var isPlaying: Bool { get async { await owner.isStudyPlaying() } }
}
