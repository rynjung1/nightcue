import AppIntents

/// The same start as the app's own intent, but declared in a Swift package.
public struct S1StartFromPackageIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "S1 Start from package"

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        Spike.shared.install()
        await Spike.shared.player.start(.packageIntent)
        return .result()
    }
}

/// Lets the app list this package's intents as its own.
public struct S1KitIntents: AppIntentsPackage {}
