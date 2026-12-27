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
    func describeCurrent() -> String { describe(Self.readCurrent()) }

    /// Asks iOS.
    static func readCurrent() -> [Output] {
        outputs(of: AVAudioSession.sharedInstance().currentRoute)
    }

    static func outputs(of route: AVAudioSessionRouteDescription?) -> [Output] {
        route?.outputs.map { Output(type: $0.portType.rawValue, id: $0.uid) } ?? []
    }
}

/// Gets the notices as iOS hands them out: one and the same object for every observer. Stays for as long as the
/// app runs.
private final class NoticeListener: NSObject, Sendable {
    private static let all = Mutex<[NoticeListener]>([])
    private let body: @Sendable (NSNotification) -> Void

    private init(_ body: @escaping @Sendable (NSNotification) -> Void) { self.body = body }

    static func add(
        to center: NotificationCenter, for names: [Notification.Name],
        _ body: @escaping @Sendable (NSNotification) -> Void
    ) {
        let listener = NoticeListener(body)
        all.withLock { $0.append(listener) }
        for name in names {
            center.addObserver(listener, selector: #selector(receive), name: name, object: nil)
        }
    }

    @objc private func receive(_ notice: NSNotification) { body(notice) }
}

/// Notes when each output notice came. It never waits, and asks iOS nothing. To be made before the player, as the
/// observers are called in the order in which they were added. Apple doesn't promise that order.
final class NoticeMoments: Sendable {
    /// Kept only to be compared, so that its address can't belong to a later notice.
    private struct Moment: @unchecked Sendable {
        let notice: NSNotification
        let time: ContinuousClock.Instant
    }

    /// Far more than can be on their way at once.
    private static let most = 32
    private let moments = Mutex<[Moment]>([])

    init(_ center: NotificationCenter = .default) {
        NoticeListener.add(to: center, for: [AVAudioSession.routeChangeNotification]) {
            [self] in
            let moment = Moment(notice: $0, time: .now)
            moments.withLock { $0 = $0.suffix(Self.most - 1) + [moment] }
        }
    }

    /// The moment of just this notice, once. Nil if none was noted.
    func take(_ notice: NSNotification) -> ContinuousClock.Instant? {
        let notice = Moment(notice: notice, time: .now)
        return moments.withLock { moments in
            guard let index = moments.firstIndex(where: { $0.notice === notice.notice }) else {
                return nil
            }
            return moments.remove(at: index).time
        }
    }
}

/// Describes what iOS reports, with its reason. For the record only: `PhoneAudio` has observers of its own.
enum PhoneNotices {
    static func observe(
        _ memory: OutputMemory, _ moments: NoticeMoments, center: NotificationCenter = .default,
        limit: Double = 1,
        read: @escaping @Sendable () -> [OutputMemory.Output] = OutputMemory.readCurrent,
        note: @escaping @Sendable (String) -> Void
    ) {
        // The first ones get the first numbers.
        _ = memory.describeCurrent()
        NoticeListener.add(to: center, for: [AVAudioSession.routeChangeNotification]) { notice in
            // The player's own observer has read the outputs by now, or waited for them in vain.
            let moment = moments.take(notice)
            let begin = ContinuousClock.now
            let wait =
                moment.map { "\(milliseconds(begin - $0)) ms after the notice" }
                ?? "moment of the notice missing"
            // The only question to iOS in here. Another one could hang, and then there would be no row, and
            // the player would hear late of what comes next.
            guard let (outputs, time) = timeReading(limit: limit, read) else {
                let result = "outputs not read elsewhere within \(Int(limit * 1000)) ms"
                return note("NOTICE route, \(routeReason(of: notice.userInfo)), \(wait), \(result)")
            }
            let result = "outputs read elsewhere in \(milliseconds(time)) ms"
            note(
                "\(text(for: notice as Notification, memory, outputs: outputs)), \(wait), \(result)"
            )
        }
        let others = [
            AVAudioSession.interruptionNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification, .AVAudioEngineConfigurationChange,
        ]
        NoticeListener.add(to: center, for: others) { note(text(for: $0 as Notification, memory)) }
    }

    private static func milliseconds(_ time: Duration) -> String {
        String(
            format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), time / .milliseconds(1))
    }

    /// What `read` finds on another thread while this one waits, as the player does it in a notice, and how long
    /// that takes. Nil without an answer in time, for example if iOS holds a lock until the notice returns.
    private static func timeReading(
        limit: Double, _ read: @escaping @Sendable () -> [OutputMemory.Output]
    ) -> (outputs: [OutputMemory.Output], time: Duration)? {
        let answer = Mutex<[OutputMemory.Output]>([])
        let isDone = DispatchSemaphore(value: 0)
        let begin = ContinuousClock.now
        DispatchQueue.global(qos: .userInteractive).async {
            let outputs = read()
            answer.withLock { $0 = outputs }
            isDone.signal()
        }
        guard isDone.wait(timeout: .now() + limit) == .success else { return nil }
        return (answer.withLock { $0 }, .now - begin)
    }

    /// `outputs` are those of now, for a notice about them. Asks iOS nothing.
    static func text(
        for notification: Notification, _ memory: OutputMemory, outputs: [OutputMemory.Output] = []
    ) -> String {
        let info = notification.userInfo ?? [:]
        switch notification.name {
        case AVAudioSession.routeChangeNotification:
            let old =
                info[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let reason = routeReason(of: info)
            // In this order, as the old ones were there first.
            let before = memory.describe(OutputMemory.outputs(of: old))
            return "NOTICE route, \(reason), \(before) to \(memory.describe(outputs))"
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

    private static func routeReason(of info: [AnyHashable: Any]?) -> String {
        let value = info?[AVAudioSessionRouteChangeReasonKey] as? UInt
        return switch value.flatMap(AVAudioSession.RouteChangeReason.init) {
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
