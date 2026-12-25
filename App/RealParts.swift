import Foundation
import NightcueCore
import NightcuePolicy
import UIKit

extension NightParts {
    /// The parts of the real app. The sound and the sensing don't exist yet, so no night can start: the microphone
    /// counts as not allowed.
    @MainActor static func real(
        _ application: UIApplication, uptime: @escaping @Sendable () -> ContinuousClock.Instant
    ) -> NightParts {
        let missing = NotBuiltYet()
        return NightParts(
            engine: missing, hearingCheck: missing, studySound: missing,
            microphoneIsAllowed: { false },
            // A stand-in. NightcueAudio will export the id of the real sound, and that has to go here with the engine.
            planner: NightPlanner(controlSignature: SignatureID(rawValue: "control")),
            // Half an hour, the default of the contract, until there is a setting for it.
            maxCueTime: { 1_800 }, sleepSignal: missing,
            makeController: { CueController(plan: $0) }, clock: WallClock(),
            uptime: uptime, extraTime: ExtraTime(application).ask)
    }
}

/// The clock of the phone.
private struct WallClock: NightcueClock {
    var now: Date { Date() }
}
