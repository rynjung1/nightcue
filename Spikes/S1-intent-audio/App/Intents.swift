import AppIntents
import S1Kit

// No `AppIntentsPackage` here or in the package: with it, the simulator refused the metadata of every
// intent of the app (`aggregateMetadataIsEmpty`). Without it, all are listed, the package's too.
#if PACKAGE_INTENT
import S1PackageIntent
#endif

struct S1StartIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "S1 Start"

    @MainActor
    func perform() async throws -> some IntentResult {
        Spike.shared.install()
        await Spike.shared.player.start(.appIntent)
        return .result()
    }
}

struct S1StopIntent: AppIntent {
    static let title: LocalizedStringResource = "S1 Stop"

    @MainActor
    func perform() async throws -> some IntentResult {
        Spike.shared.install()
        Spike.shared.log.add(.stopRequested(.appIntent))
        Spike.shared.player.stop(.stopIntent)
        return .result()
    }
}

/// Offers both intents to Shortcuts, Siri and Spotlight without any setup.
struct S1Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: S1StartIntent(), phrases: ["Start the \(.applicationName) loop"],
            shortTitle: "S1 Start", systemImageName: "play")
        AppShortcut(
            intent: S1StopIntent(), phrases: ["Stop the \(.applicationName) loop"],
            shortTitle: "S1 Stop", systemImageName: "stop")
    }
}
