import AVFoundation
import NightcueCore
import SwiftUI

@main
struct S4StudyAudioApp: App {
    var body: some Scene {
        WindowGroup { ProbeScreen() }
    }

    /// Also runs when Shortcuts launches the app in the background. Starts nothing.
    init() { S4.prepare() }
}

/// The parts, put together once.
@MainActor enum S4 {
    static let levels = [-14, -9, -5, 0]
    static let levelKey = "level"

    static let record = Record(
        file: .applicationSupportDirectory.appending(path: "S4/record.txt"))

    static let probe = Probe(
        hardware: PhoneAudio(), session: PhoneSession(), now: clock(),
        grants: {
            let session = AVAudioSession.sharedInstance()
            let buffer = (session.ioBufferDuration * 1000).formatted(
                .number.precision(.fractionLength(1)))
            return ", buffer \(buffer) ms, \(Int(session.sampleRate)) Hz"
        },
        record: { time, text in
            // In order, unlike a task for each.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { record.add(time, text, phone: phoneState) }
            }
        })

    static func prepare() {
        let probe = probe
        // After PhoneAudio's own observers.
        PhoneNotices.observe { probe.note($0) }
        for (name, text) in [
            (UIApplication.protectedDataWillBecomeUnavailableNotification, "iPhone locked"),
            (UIApplication.protectedDataDidBecomeAvailableNotification, "iPhone unlocked"),
        ] {
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
                _ in
                probe.note(text)
            }
        }
    }

    /// By whether protected files can be read. Not checked: how soon after the lock iOS says so, and that
    /// it does without a passcode.
    private static var phoneState: String {
        let app = UIApplication.shared
        return (app.isProtectedDataAvailable ? "unlocked" : "locked")
            + (app.applicationState == .active ? ", app open" : "")
    }

    /// Goes on while the phone sleeps.
    private nonisolated static func clock() -> @Sendable () -> Double {
        var base = mach_timebase_info()
        mach_timebase_info(&base)
        let seconds = Double(base.numer) / Double(base.denom) / 1e9
        return { Double(mach_continuous_time()) * seconds }
    }

    static func start(_ mode: Mode, from origin: String) async throws {
        keepAwake()
        // Refuses nothing: an unknown value counts as the softest.
        let stored = UserDefaults.standard.integer(forKey: levelKey)
        let isStored = UserDefaults.standard.object(forKey: levelKey) != nil
        let level = isStored && levels.contains(stored) ? stored : -14
        try await probe.start(mode, level: DBFS(value: Double(level)), from: origin)
    }

    /// Long enough for the last sample, also if nothing plays and the phone gets locked.
    private static func keepAwake() {
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let finish: @MainActor @Sendable () -> Void = {
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask { finish() }
        Task {
            try? await Task.sleep(for: .seconds(Probe.patience + 2))
            finish()
        }
    }
}
