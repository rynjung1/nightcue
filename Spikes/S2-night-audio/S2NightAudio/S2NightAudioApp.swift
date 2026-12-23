import SwiftUI

@main
struct S2NightAudioApp: App {
    static let folder = URL.applicationSupportDirectory.appending(
        path: "Nights", directoryHint: .isDirectory)
    static let controller = NightController(hardware: AudioSystem(), folder: folder)

    var body: some Scene {
        WindowGroup {
            NightScreen(controller: Self.controller)
        }
    }

    init() {
        // Both also run while the phone is locked, as long as the app has audio.
        repeatEvery(1) { Self.controller.tick() }
        // Often enough that no tone is late.
        repeatEvery(0.2) { Self.controller.playDueTone() }
    }

    private func repeatEvery(_ seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void)
    {
        let timer = Timer(timeInterval: seconds, repeats: true) { _ in
            MainActor.assumeIsolated { action() }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
}
