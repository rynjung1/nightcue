import AppIntents
import S1Kit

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

/// Makes the package's intent part of the app.
struct S1AppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [S1KitIntents.self] }
}
