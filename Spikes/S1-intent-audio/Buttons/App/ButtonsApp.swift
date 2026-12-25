import ButtonsKit
import SwiftUI
import UIKit

@main
struct ButtonsApp: App {
    init() {
        Surroundings.appInitFinished { UIApplication.shared.isProtectedDataAvailable }
    }

    var body: some Scene {
        WindowGroup { TrialScreen() }
    }
}
