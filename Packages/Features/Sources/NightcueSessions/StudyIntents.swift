import AppIntents
import Foundation
import NightcueCore

/// Why an action failed, as iOS may show it on a locked phone. It never says what went wrong
/// beneath: that could name a subject or a file.
public enum StudyIntentError: Error, Equatable, CustomLocalizedStringResourceConvertible {
    case notStarted, notStopped

    /// What Ryan reads.
    public var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notStarted: "The study session couldn't be started. Open Nightcue to check."
        case .notStopped: "The study session couldn't be stopped properly. Open Nightcue to check."
        }
    }
}

// Xcode reads the titles, the modes and the summaries of both actions from the source, so they have to
// be written out here. A test compares the titles with those of the setup guide.

/// Starts a study session, or goes on with the last one, without opening Nightcue.
///
/// iOS lets an `AudioPlaybackIntent` start sound in the background.
public struct StartStudySession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Start Study Session"
    public static let description: IntentDescription? = IntentDescription(
        "Starts a study session in Nightcue and plays the sound of its subject over your music.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    public static var parameterSummary: some ParameterSummary {
        Summary("Start a study session in \(\.$app)")
    }

    /// The app that Ryan studies in.
    @Parameter(title: "Study App")
    public var app: StudyAppChoice

    /// What the app has registered. A test sets it, as iOS only fills it in when it runs the action.
    @Dependency var access: TrackerAccess

    /// For iOS, which sets the app before it runs the action.
    public init() {}

    /// For a button.
    public init(app: StudyAppChoice) {
        self.app = app
    }

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Starts the session. One without headphones or without a subject is silent, and no failure.
    ///
    /// Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        do {
            // An action can't know whether music plays, and over music the sound is right either way.
            try await access.current().start(app: app.app, mode: .overMusic)
        } catch {
            throw StudyIntentError.notStarted
        }
    }
}

/// Stops the study session of one app, without opening Nightcue.
public struct StopStudySession: AppIntent {
    public static let title: LocalizedStringResource = "Stop Study Session"
    public static let description: IntentDescription? = IntentDescription(
        "Stops the study session of an app in Nightcue. A session of another app goes on.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    public static var parameterSummary: some ParameterSummary {
        Summary("Stop the study session in \(\.$app)")
    }

    /// The app that Ryan has stopped studying in.
    @Parameter(title: "Study App")
    public var app: StudyAppChoice

    /// What the app has registered. A test sets it, as iOS only fills it in when it runs the action.
    @Dependency var access: TrackerAccess

    /// For iOS, which sets the app before it runs the action.
    public init() {}

    /// For a button.
    public init(app: StudyAppChoice) {
        self.app = app
    }

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Stops the session. If it belongs to another app nothing happens, and that is no failure.
    ///
    /// Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        do {
            try await access.current().stop(app: app.app)
        } catch {
            throw StudyIntentError.notStopped
        }
    }
}
