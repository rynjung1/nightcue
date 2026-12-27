import AVFoundation
import NightcueAudio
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
    /// The one that the app will use, as it is.
    static let player = AudioServices.shared.studySound
    static let sounds = SignatureCatalog.subjects + [SignatureCatalog.control]
    static let soundKey = "sound"
    static let modeKey = "mode"

    static let record = Record(
        file: .applicationSupportDirectory.appending(path: "S4/record.txt"))

    private static let outputs = OutputMemory()

    static let probe = Probe(
        player: player, now: clock(),
        grants: {
            let session = AVAudioSession.sharedInstance()
            let buffer = (session.ioBufferDuration * 1000).formatted(
                .number.precision(.fractionLength(1)))
            return ", buffer \(buffer) ms, \(Int(session.sampleRate)) Hz"
        },
        outputs: { outputs.describeCurrent() },
        record: { record.add($0, $1, phone: phoneState) })

    static let check = CheckProbe(
        check: AudioServices.shared.hearingCheck, probe: probe,
        phone: .init(
            outputs: { outputs.describeCurrent() },
            outputTypes: { OutputMemory.readCurrent().map(\.type) },
            inputs: { ComparisonPhone.describeInputs() },
            isOtherAudioPlaying: { AVAudioSession.sharedInstance().isOtherAudioPlaying },
            permission: { "\(AudioServices.shared.microphonePermission)" }),
        now: clock())

    static let comparison = Comparison(
        hardware: ComparisonPhone {
            AudioServices.shared.microphonePermission == .granted
        },
        describe: { outputs.describe($0) }, now: clock(), add: { probe.add($0) })

    static func prepare() {
        // Before `probe` makes the player, whose observers then come second.
        let moments = NoticeMoments()
        let probe = probe
        // And these come last.
        PhoneNotices.observe(outputs, moments) { probe.note($0) }
        probe.beforePlay = {
            await comparison.stop(because: "the study sound")
            await check.cancel()
        }
        comparison.beforeStart = {
            await probe.stop()
            await check.cancel()
            probe.beginRun()
            // Before the comparison itself reads it.
            await check.notePermission()
        }
        let center = NotificationCenter.default
        _ = center.addObserver(
            forName: UIApplication.didFinishLaunchingNotification, object: nil, queue: nil
        ) { _ in
            MainActor.assumeIsolated { probe.hasLaunched() }
        }
        _ = center.addObserver(
            forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil,
            queue: nil
        ) { _ in
            probe.noteLock()
        }
        _ = center.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil,
            queue: nil
        ) { _ in
            probe.note("iPhone unlocked")
        }
        // The module ends its own sounds.
        for name in [
            AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification,
        ] {
            _ = center.addObserver(forName: name, object: nil, queue: nil) { notice in
                let type = notice.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard type != AVAudioSession.InterruptionType.ended.rawValue else { return }
                Task { @MainActor in await comparison.stop(because: "a call or iOS") }
            }
        }
        Task {
            while true {
                await probe.look()
                await check.look()
                try? await Task.sleep(for: .seconds(Probe.lookInterval))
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

    /// What is chosen on the screen, also for Shortcuts.
    private static var choice: (sound: SignatureID, mode: ListeningMode) {
        let defaults = UserDefaults.standard
        let sound = sounds.first { $0.rawValue == defaults.string(forKey: soundKey) } ?? sounds[0]
        let mode = defaults.string(forKey: modeKey).flatMap(ListeningMode.init) ?? .overMusic
        return (sound, mode)
    }

    static func start(from origin: String) async throws {
        try await probe.start(choice.sound, choice.mode, from: origin)
    }

    // MARK: The hearing check

    static func askForMicrophone() async {
        // The first question is to be timed before anything else asks iOS.
        await check.notePermission()
        _ = await AudioServices.shared.askForMicrophone()
        await check.notePermission()
    }

    static func beginCheck(_ source: CheckSource, call: CallState) async {
        await comparison.stop(because: "a check")
        await check.begin(choice.sound, source, call: call)
    }

    static func compare(_ kind: ComparisonKind) async {
        await comparison.start(kind, choice.sound)
    }

    static func stopAll() async {
        // First, as it doesn't wait for iOS.
        await comparison.stop(because: "the button")
        await check.cancel()
        await probe.stop()
    }

    static func startLater() {
        keepAwake()
        probe.startLater(choice.sound, choice.mode, from: "the button, 15 s later")
    }

    /// Until the start in 15 s has had its 3 s for headphones. Nothing plays until then, so iOS would suspend
    /// the app once the phone is locked.
    private static func keepAwake() {
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let finish: @MainActor @Sendable () -> Void = {
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask { finish() }
        Task {
            try? await Task.sleep(for: .seconds(Probe.delay + 5))
            finish()
        }
    }
}
