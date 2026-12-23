import AppIntents

/// For Shortcuts. They run on a locked iPhone without opening the app, and name no subject.
struct ActivateOnlyAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: activation only"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(.activation, from: "Shortcuts")
        // Nothing plays, so only the action itself keeps the app awake until the last sample.
        try await Task.sleep(for: .seconds(11))
        return .result()
    }
}

struct SilenceAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: activation with silence"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(.silence, from: "Shortcuts")
        return .result()
    }
}

struct SoundAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: with the sound"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(.sound, from: "Shortcuts")
        return .result()
    }
}

struct LowerAAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: lower, way A"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(.lowerA, from: "Shortcuts")
        return .result()
    }
}

struct LowerBAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: lower, way B"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(.lowerB, from: "Shortcuts")
        return .result()
    }
}

struct StopAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: stop"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await S4.probe.stop()
        return .result()
    }
}
