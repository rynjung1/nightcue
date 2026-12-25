import AppIntents
import Foundation
import WidgetKit

// No `AppIntentsPackage` here, in the app or in the extension. In task 1b, iOS on the simulator refused
// every action of the app with it, and NightcueSessions has none.

/// Which action it was.
public enum Action: String, Codable, Sendable {
    case start = "Start"
    case stopA = "Stop A"
    case stopB = "Stop B"

    /// Notes where the action runs, before anything that could take long, and then does it.
    func run() async {
        let id = UUID()
        await NoteLog.shared.add(.ran(self, id: id, await Surroundings.now()))
        let outcome: Outcome
        if ProcessKind.current == .app {
            outcome =
                switch self {
                case .start: await LoopPlayer.shared.start()
                case .stopA, .stopB: await LoopPlayer.shared.stop()
                }
        } else {
            outcome = .noSoundHere
        }
        await NoteLog.shared.add(.did(id: id, outcome))
        // A control doesn't draw the widget again by itself, and the widget shows these notes.
        if ProcessKind.current == .widgetExtension { WidgetCenter.shared.reloadAllTimelines() }
    }
}

public struct TrialStart: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Trial Start"
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}
    public func perform() async throws -> some IntentResult {
        await Action.start.run()
        return .result()
    }
}

public struct TrialStopA: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Trial Stop A"
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}
    public func perform() async throws -> some IntentResult {
        await Action.stopA.run()
        return .result()
    }
}

public struct TrialStopB: AppIntent {
    public static let title: LocalizedStringResource = "Trial Stop B"
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}
    public func perform() async throws -> some IntentResult {
        await Action.stopB.run()
        return .result()
    }
}
