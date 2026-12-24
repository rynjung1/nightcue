import S1Kit
import SwiftUI
import UIKit

@main
struct S1App: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup { TrialScreen(log: Spike.shared.log, player: Spike.shared.player) }
    }
}

/// Runs at every launch, also when an intent launches the app without a scene.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Spike.shared.install()
        S1Shortcuts.updateAppShortcutParameters()
        return true
    }
}
