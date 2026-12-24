import AppIntents

/// For Shortcuts. They run on a locked iPhone without opening the app, and name no subject.
struct StartAction: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S4: start"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        try await S4.start(from: "Shortcuts")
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
