import AVFAudio
import UIKit

/// The one log and one player of the process, and what it observes.
@MainActor
public final class Spike {
    public static let shared = Spike()

    public let log = EventLog()
    public let player: LoopPlayer
    private var installed = false

    private init() {
        player = LoopPlayer(log: log)
    }

    /// Records the launch, then starts observing and the one-second beat. Only the first call counts.
    /// Called at launch, and by each intent in case it comes first.
    public func install() {
        guard !installed else { return }
        installed = true
        log.add(.launched)
        observe(
            AVAudioSession.interruptionNotification,
            keys: [
                AVAudioSessionInterruptionTypeKey, AVAudioSessionInterruptionReasonKey,
            ]
        ) { [log, player] values in
            if values[0] == AVAudioSession.InterruptionType.began.rawValue {
                log.add(.interruptionBegan(reason: values[1] ?? 0))
                player.stop(.interruption)
            } else {
                log.add(.interruptionEnded)
            }
        }
        observe(
            AVAudioSession.routeChangeNotification, keys: [AVAudioSessionRouteChangeReasonKey]
        ) { [log, player] values in
            let reason = values[0] ?? 0
            log.add(.routeChanged(reason: reason))
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                player.stop(.outputUnplugged)
            }
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { [player] _ in
            player.stop(.mediaServicesReset)
        }
        observe(UIScene.willConnectNotification) { [log] _ in
            log.add(.screenConnected)
        }
        observe(UIApplication.protectedDataWillBecomeUnavailableNotification) { [log] _ in
            log.add(.protectedDataClosing)
        }
        observe(UIApplication.protectedDataDidBecomeAvailableNotification) { [log] _ in
            log.add(.protectedDataOpened)
        }
        Task {
            while true {
                try? await Task.sleep(for: .seconds(1))
                beat()
            }
        }
    }

    private func beat() {
        log.add(
            .beat(
                Beat(
                    state: Self.appState,
                    protectedDataAvailable: UIApplication.shared.isProtectedDataAvailable,
                    loopRuns: player.checkRuns())))
    }

    private static var appState: AppState {
        switch UIApplication.shared.applicationState {
        case .active: .active
        case .inactive: .inactive
        case .background: .background
        @unknown default: .background
        }
    }

    /// Observes for as long as the process lives, on the main queue, and passes on numbers only.
    private func observe(
        _ name: Notification.Name, keys: [String] = [],
        then: @escaping @MainActor @Sendable ([UInt?]) -> Void
    ) {
        _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            note in
            let values = keys.map { note.userInfo?[$0] as? UInt }
            MainActor.assumeIsolated { then(values) }
        }
    }
}
