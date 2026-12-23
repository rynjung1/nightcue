import SwiftUI

@main
struct S2NightAudioApp: App {
    static let controller = NightController(
        hardware: AudioSystem(),
        folder: .applicationSupportDirectory.appending(path: "Nights", directoryHint: .isDirectory))

    var body: some Scene {
        WindowGroup {
            NightScreen(controller: Self.controller)
        }
    }

    init() {
        // Also runs while the phone is locked, as long as the app has audio.
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { Self.controller.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
}
