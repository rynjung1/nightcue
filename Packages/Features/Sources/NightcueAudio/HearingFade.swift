import Foundation
import NightcueCore

/// Why a hearing check didn't begin, apart from what `HearingCheckError` says.
public enum HearingCheckRefusal: Error, Equatable, Sendable {
    /// The night couldn't listen either, and without the permission iOS may play in another way than at night.
    case microphoneNotAllowed
    /// Neither only headphones nor only the phone's own speaker: a car, AirPlay, HDMI, a hands-free headset, both at
    /// once, or something unknown. The sound may come late there, and then the level would be too high.
    case unsuitableOutput
    /// The outputs changed while the check was beginning.
    case outputsChanged
}

/// Finds the quietest level that is heard, by letting a signature rise very slowly until somebody answers.
///
/// What it returns becomes the night's ceiling. So whenever there is doubt, it ends without a level.
final class HearingFade: HearingCheck {
    static let start = DBFS(value: -80)
    static let top = DBFS(value: -20)

    /// From here on somebody could hear it, and it rises slowly. A first guess, checked with Ryan. It changes
    /// only how long a check takes.
    static let audibleInEarbuds = -65.0
    static let audibleOnSpeakerAtOneMeter = -55.0
    static let audibleOnSpeaker = -65.0 ... -35.0
    /// For each doubling of the distance.
    static let decibelsPerDoubling = 6.0

    private let owner: AudioOwner

    init(owner: AudioOwner) { self.owner = owner }

    /// Returns once the sound is being rendered. Throws `.interrupted` while another app plays or iOS refuses
    /// the audio, `.notRunning` if `cancel` or another `begin` was called meanwhile, and `HearingCheckRefusal`. It
    /// never asks for the microphone.
    func begin(signature: SignatureID, source: SoundSource) async throws {
        let rise = SoundRise(
            top: Self.top, slowFrom: DBFS(value: Self.audibleLevel(of: source)),
            slowFromInHeadphones: DBFS(value: Self.audibleInEarbuds))
        try await owner.startCheck(signature, level: Self.start, rise)
    }

    func heard() async throws -> DBFS {
        // A rounding error must not put it above.
        min(try await owner.answerCheck(), Self.top)
    }

    func cancel() async { await owner.stopCheck() }

    static func audibleLevel(of source: SoundSource) -> Double {
        switch source {
        case .earbuds: return audibleInEarbuds
        case .speaker(let distance):
            guard distance.isFinite, distance > 0 else { return audibleOnSpeaker.lowerBound }
            let level = audibleOnSpeakerAtOneMeter + decibelsPerDoubling * log2(distance)
            return min(max(level, audibleOnSpeaker.lowerBound), audibleOnSpeaker.upperBound)
        }
    }
}
