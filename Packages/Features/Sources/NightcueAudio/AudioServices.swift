import NightcueCore

/// Whether Nightcue may use the microphone.
public enum MicrophonePermission: Sendable {
    case granted, notAsked, denied
}

/// What the app gets from this module. There is one for the whole process, because two owners of the audio
/// would play over each other. Making it activates no session, starts no engine and asks for nothing.
public final class AudioServices: Sendable {
    public static let shared = AudioServices()

    /// The signature while studying.
    public let studySound: any StudySoundPlayer

    /// Finds the quietest level that is heard. It needs the microphone's permission, as the night does, and
    /// records nothing.
    public let hearingCheck: any HearingCheck

    private init() {
        let owner = AudioOwner(hardware: PhoneAudio())
        studySound = StudyLoop(owner: owner)
        hearingCheck = HearingFade(owner: owner)
    }

    /// Asks nobody.
    public var microphonePermission: MicrophonePermission { PhoneAudio.microphonePermission() }

    /// Shows the system's question, if it was never answered. Returns what is allowed then.
    public func askForMicrophone() async -> MicrophonePermission {
        await PhoneAudio.askForMicrophone()
    }
}
