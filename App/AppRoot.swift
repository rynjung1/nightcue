import AppIntents
import NightcueSessions
import SwiftUI

/// What the app has once, for as long as it runs. Nothing here opens the store before an action or a screen needs it.
@MainActor enum AppRoot {
    /// The folder of everything Nightcue keeps on the phone, for nothing else.
    static let folder = URL.applicationSupportDirectory.appending(
        path: "Nightcue", directoryHint: .isDirectory)

    /// The only clock for lengths of time. The data and the access compare their times with each other, so both get
    /// this one. Nobody can set it, and it goes on while the phone sleeps.
    nonisolated static let uptime: @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }

    /// The app's data. Made at the first use, which is always later than the `init` of the app: this may only run on
    /// the main actor, and it needs `UIApplication.shared`, which may not exist before.
    static let data = AppData(folder: folder, parts: .real(.shared, uptime: uptime))

    /// The way of the actions in Shortcuts to the data. There is only one, as two wouldn't wait for each other. It asks
    /// for the tracker each time, because there is another one after everything was deleted.
    nonisolated static let access = TrackerAccess(uptime: uptime) { try await data.tracker() }

    /// Lets iOS run the actions. Call it in the `init` of the app: iOS can also start the app only for an action, and
    /// one that finds no access ends the app.
    static func register() {
        AppDependencyManager.shared.add(dependency: access)
    }

    /// Tells the night coordinator that the user has opened the app, if this phase says so. The app may also run
    /// without a screen, for an action, and then nobody has to be awake.
    ///
    /// If the store can't be opened, nothing happens. The study sound is then as careful as before.
    static func sceneChanged(to phase: ScenePhase, in data: AppData) async {
        guard phase == .active else { return }
        try? await data.coordinator().appWasOpened()
    }
}
