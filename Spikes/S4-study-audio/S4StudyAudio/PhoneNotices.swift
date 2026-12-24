import AVFoundation
import Synchronization

/// Tells whether an output was there before. It keeps the ids only while the app runs, and gives out nothing
/// but "same" and "other".
final class OutputMemory: Sendable {
    struct Output: Equatable {
        let type: String
        let id: String
    }

    private let ids = Mutex<Set<String>>([])

    func remember(_ outputs: [Output]) { ids.withLock { $0.formUnion(outputs.map(\.id)) } }

    /// The types, each with whether any output so far had the same id. Remembers them.
    func describe(_ outputs: [Output]) -> String {
        guard !outputs.isEmpty else { return "no output" }
        return ids.withLock { ids in
            let texts = outputs.map { "\($0.type) (\(ids.contains($0.id) ? "same" : "other"))" }
            ids.formUnion(outputs.map(\.id))
            return texts.sorted().joined(separator: "+")
        }
    }
}

/// Describes what iOS reports, with its reason. For the record only: `PhoneAudio` has observers of its own.
enum PhoneNotices {
    static func observe(
        _ center: NotificationCenter = .default, note: @escaping @Sendable (String) -> Void
    ) {
        let memory = OutputMemory()
        memory.remember(outputs(AVAudioSession.sharedInstance().currentRoute))
        for name in [
            AVAudioSession.routeChangeNotification, AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification, .AVAudioEngineConfigurationChange,
        ] {
            // Stays for as long as the app runs.
            _ = center.addObserver(forName: name, object: nil, queue: nil) {
                note(text(for: $0, memory))
            }
        }
    }

    static func text(for notification: Notification, _ memory: OutputMemory) -> String {
        let info = notification.userInfo ?? [:]
        switch notification.name {
        case AVAudioSession.routeChangeNotification:
            let old =
                info[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let reason = routeReason(info[AVAudioSessionRouteChangeReasonKey] as? UInt)
            memory.remember(outputs(old))
            let types = outputs(old).map(\.type).sorted().joined(separator: "+")
            return "NOTICE route, \(reason), \(types.isEmpty ? "no output" : types) to "
                + memory.describe(outputs(AVAudioSession.sharedInstance().currentRoute))
        case AVAudioSession.interruptionNotification:
            let type = info[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type != AVAudioSession.InterruptionType.ended.rawValue else {
                let options = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let resumes = AVAudioSession.InterruptionOptions(rawValue: options)
                    .contains(.shouldResume)
                return "NOTICE interruption ended, \(resumes ? "may" : "should not") resume"
            }
            let reason = info[AVAudioSessionInterruptionReasonKey] as? UInt
            return "NOTICE interruption began, reason \(reason.map(String.init) ?? "none")"
        case AVAudioSession.mediaServicesWereLostNotification: return "NOTICE services lost"
        case AVAudioSession.mediaServicesWereResetNotification: return "NOTICE services reset"
        case .AVAudioEngineConfigurationChange: return "NOTICE engine configuration changed"
        default: return "NOTICE unknown"
        }
    }

    private static func outputs(
        _ route: AVAudioSessionRouteDescription?
    ) -> [OutputMemory.Output] {
        route?.outputs.map { .init(type: $0.portType.rawValue, id: $0.uid) } ?? []
    }

    private static func routeReason(_ value: UInt?) -> String {
        switch value.flatMap(AVAudioSession.RouteChangeReason.init) {
        case .newDeviceAvailable: "new device"
        case .oldDeviceUnavailable: "old device gone"
        case .categoryChange: "category"
        case .override: "override"
        case .wakeFromSleep: "wake"
        case .noSuitableRouteForCategory: "no suitable route"
        case .routeConfigurationChange: "route configuration"
        default: "unknown reason"
        }
    }
}
