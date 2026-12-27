import AVFoundation
import Synchronization

/// Gives each output a number, in the order in which they appear, for as long as the app runs. It gives out
/// the type and the number, never the id.
final class OutputMemory: Sendable {
    struct Output: Equatable {
        let type: String
        let id: String
    }

    private let numbers = Mutex<[String: Int]>([:])

    func describe(_ outputs: [Output]) -> String {
        guard !outputs.isEmpty else { return "no output" }
        return numbers.withLock { numbers in
            let texts = outputs.map { output in
                let number = numbers[output.id] ?? numbers.count + 1
                numbers[output.id] = number
                return "\(output.type) (output \(number))"
            }
            return texts.joined(separator: "+")
        }
    }

    /// The outputs of now.
    func describeCurrent() -> String { describe(AVAudioSession.sharedInstance().currentRoute) }

    func describe(_ route: AVAudioSessionRouteDescription?) -> String {
        describe(route?.outputs.map { Output(type: $0.portType.rawValue, id: $0.uid) } ?? [])
    }
}

/// Describes what iOS reports, with its reason. For the record only: `PhoneAudio` has observers of its own.
enum PhoneNotices {
    static func observe(
        _ memory: OutputMemory,
        note: @escaping @Sendable (String) -> Void
    ) {
        // The first ones get the first numbers.
        _ = memory.describeCurrent()
        for name in [
            AVAudioSession.routeChangeNotification, AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification, .AVAudioEngineConfigurationChange,
        ] {
            // Stays for as long as the app runs.
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
                // First, as nothing else has touched the outputs here since the notice. The time of the row
                // is later by this.
                let isRoute = $0.name == AVAudioSession.routeChangeNotification
                let reading = isRoute ? ", " + describeReading() : ""
                note(text(for: $0, memory) + reading)
            }
        }
    }

    /// How long the outputs take to read on another thread while this one waits, as the player does it in a
    /// notice. If iOS holds a lock until the notice returns, there is no answer.
    static func describeReading(
        limit: Double = 1,
        _ read: @escaping @Sendable () -> Void = {
            _ = AVAudioSession.sharedInstance().currentRoute.outputs
        }
    ) -> String {
        let isDone = DispatchSemaphore(value: 0)
        let begin = ContinuousClock.now
        DispatchQueue.global(qos: .userInteractive).async {
            read()
            isDone.signal()
        }
        guard isDone.wait(timeout: .now() + limit) == .success else {
            return "outputs not read elsewhere within \(Int(limit * 1000)) ms"
        }
        let time = (ContinuousClock.now - begin) / .milliseconds(1)
        let text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), time)
        return "outputs read elsewhere in \(text) ms"
    }

    static func text(for notification: Notification, _ memory: OutputMemory) -> String {
        let info = notification.userInfo ?? [:]
        switch notification.name {
        case AVAudioSession.routeChangeNotification:
            let old =
                info[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let reason = routeReason(info[AVAudioSessionRouteChangeReasonKey] as? UInt)
            // In this order, as the old ones were there first.
            let before = memory.describe(old)
            return "NOTICE route, \(reason), \(before) to \(memory.describeCurrent())"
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
