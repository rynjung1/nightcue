import SwiftUI

/// The app. It shows only a placeholder until the screens exist, but the actions in Shortcuts already work.
@main
struct NightcueApp: App {
    @Environment(\.scenePhase) private var phase

    init() { AppRoot.register() }

    var body: some Scene {
        WindowGroup {
            Text("Nightcue")
        }
        // Also the first phase, as a scene can begin as active.
        .onChange(of: phase, initial: true) { _, phase in
            Task { await AppRoot.sceneChanged(to: phase, in: AppRoot.data) }
        }
    }
}
