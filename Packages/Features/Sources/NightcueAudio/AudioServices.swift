import NightcueCore

/// What the app gets from this module. There is one for the whole process, because two owners of the audio
/// would play over each other. Making it activates no session, starts no engine and asks for nothing.
public final class AudioServices: Sendable {
    public static let shared = AudioServices()

    /// The signature while studying.
    public let studySound: any StudySoundPlayer

    private init() { studySound = StudyLoop(owner: AudioOwner(hardware: PhoneAudio())) }
}
