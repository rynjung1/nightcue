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

extension TrackerAccess {
    /// What every start action does. A session without headphones or without a subject is silent, and
    /// that is no failure. Throws only ``StudyIntentError``.
    func start(_ app: StudyApp) async throws {
        do {
            // An action can't know whether music plays, and over music the sound is right either way.
            try await start(app: app, mode: .overMusic)
        } catch {
            throw StudyIntentError.notStarted
        }
    }

    /// What every stop action does. If the session belongs to another app nothing happens, and that
    /// is no failure. Throws only ``StudyIntentError``.
    func stop(_ app: StudyApp) async throws {
        do {
            try await stop(app: app)
        } catch {
            throw StudyIntentError.notStopped
        }
    }
}

// One action for each app, without anything to choose: iOS 26.5 can lose a choice and ask for it at
// each run, which no automation can wait for.
//
// Xcode reads the title, the modes and the rest from the source of each action, so they can't be shared.
// The names of the types may never change: Shortcuts keeps them in what Ryan has set up.
//
// The stops are of the audio kind too: it is for what plays, pauses or otherwise changes sound, and runs in
// the app, where the session is, also if a widget has the button.
//
// `access` is what the app has registered. iOS fills it in only when it runs the action. A test sets it,
// and then for all the actions at once.

/// Starts a study session in Google Docs, or goes on with the last one, without opening Nightcue.
public struct StartGoogleDocsSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Start Google Docs Session"
    public static let description: IntentDescription? = IntentDescription(
        "Starts a study session in Google Docs and plays the sound of its subject over your music.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Starts the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.start(.googleDocs)
    }
}

/// Stops the study session in Google Docs, without opening Nightcue.
public struct StopGoogleDocsSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Stop Google Docs Session"
    public static let description: IntentDescription? = IntentDescription(
        "Stops the study session in Google Docs. A session of another app goes on.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Stops the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.stop(.googleDocs)
    }
}

/// Starts a study session in Quizlet, or goes on with the last one, without opening Nightcue.
public struct StartQuizletSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Start Quizlet Session"
    public static let description: IntentDescription? = IntentDescription(
        "Starts a study session in Quizlet and plays the sound of its subject over your music.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Starts the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.start(.quizlet)
    }
}

/// Stops the study session in Quizlet, without opening Nightcue.
public struct StopQuizletSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Stop Quizlet Session"
    public static let description: IntentDescription? = IntentDescription(
        "Stops the study session in Quizlet. A session of another app goes on.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Stops the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.stop(.quizlet)
    }
}

/// Starts a study session in GoodNotes, or goes on with the last one, without opening Nightcue.
public struct StartGoodNotesSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Start GoodNotes Session"
    public static let description: IntentDescription? = IntentDescription(
        "Starts a study session in GoodNotes and plays the sound of its subject over your music.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Starts the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.start(.goodNotes)
    }
}

/// Stops the study session in GoodNotes, without opening Nightcue.
public struct StopGoodNotesSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Stop GoodNotes Session"
    public static let description: IntentDescription? = IntentDescription(
        "Stops the study session in GoodNotes. A session of another app goes on.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Stops the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.stop(.goodNotes)
    }
}

/// Starts a study session on paper, or goes on with the last one, without opening Nightcue.
public struct StartPaperSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Start Paper Session"
    public static let description: IntentDescription? = IntentDescription(
        "Starts a study session on paper and plays the sound of its subject over your music.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Starts the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.start(.paper)
    }
}

/// Stops the study session on paper, without opening Nightcue.
public struct StopPaperSession: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "Stop Paper Session"
    public static let description: IntentDescription? = IntentDescription(
        "Stops the study session on paper. A session of another app goes on.")
    public static let supportedModes: IntentModes = .background
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    public static let isDiscoverable: Bool = true

    @Dependency var access: TrackerAccess

    /// For iOS, and for a button.
    public init() {}

    /// Called by iOS.
    public func perform() async throws -> some IntentResult {
        try await run(with: access)
        return .result()
    }

    /// Stops the session. Throws only ``StudyIntentError``.
    public func run(with access: TrackerAccess) async throws {
        try await access.stop(.paper)
    }
}
