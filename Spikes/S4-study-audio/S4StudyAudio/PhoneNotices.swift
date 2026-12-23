import AVFoundation

/// Describes what iOS reports, with its reason. For the record only: `PhoneAudio` has observers of its own.
enum PhoneNotices {
    static func observe(
        _ center: NotificationCenter = .default, note: @escaping @Sendable (String) -> Void
    ) {
        for name in [
            AVAudioSession.routeChangeNotification, AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification, .AVAudioEngineConfigurationChange,
        ] {
            // Stays for as long as the app runs.
            _ = center.addObserver(forName: name, object: nil, queue: nil) { note(text(for: $0)) }
        }
    }

    static func text(for notification: Notification) -> String {
        let info = notification.userInfo ?? [:]
        switch notification.name {
        case AVAudioSession.routeChangeNotification:
            let old =
                info[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let reason = routeReason(info[AVAudioSessionRouteChangeReasonKey] as? UInt)
            return "NOTICE route, \(reason), \(types(old)) to "
                + types(AVAudioSession.sharedInstance().currentRoute)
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

    private static func types(_ route: AVAudioSessionRouteDescription?) -> String {
        let types = route?.outputs.map(\.portType.rawValue).sorted() ?? []
        return types.isEmpty ? "no output" : types.joined(separator: "+")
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
