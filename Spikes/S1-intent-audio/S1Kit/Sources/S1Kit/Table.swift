import Foundation

/// One line of the table on screen.
public struct Row: Equatable, Sendable {
    /// Since the start of the trial.
    public var seconds: Double
    public var text: String
    public var isGap = false
}

/// The events between two taps on New trial. The first trial starts with the first event.
public struct Trial: Equatable, Sendable, Identifiable {
    /// 1 for the first trial in the log.
    public var id: Int
    public var rows: [Row]
    /// The longest time without a beat, in seconds.
    public var longestGap: Double

    /// Beats further apart than this mean that the process didn't run.
    static let gapLimit = 3.0

    public static func all(from entries: [Entry]) -> [Trial] {
        var parts: [[Entry]] = []
        for entry in entries {
            if entry.event == .trialStarted || parts.isEmpty { parts.append([]) }
            parts[parts.count - 1].append(entry)
        }
        return parts.enumerated().map { Trial(id: $0.offset + 1, entries: $0.element) }
    }

    init(id: Int, entries: [Entry]) {
        self.id = id
        rows = []
        longestGap = 0
        guard let start = entries.first?.time else { return }
        var lastAlive = start
        var shown: Beat?
        var hidden: (beat: Beat, seconds: Double)?

        for entry in entries {
            let seconds = entry.time.timeIntervalSince(start)
            let gap = entry.time.timeIntervalSince(lastAlive)
            let isBeat = if case .beat = entry.event { true } else { false }
            let launched = entry.event == .launched
            // The first beat of a new process always shows, so that its state can be read.
            if launched { shown = nil }

            if isBeat || launched || gap > Self.gapLimit {
                longestGap = max(longestGap, gap)
                if gap > Self.gapLimit {
                    let length = String(format: "%.1f s", gap)
                    let text =
                        launched
                        ? "suspended or closed for \(length), then started anew"
                        : "suspended for \(length)"
                    rows.append(Row(seconds: seconds - gap, text: text, isGap: true))
                }
                lastAlive = entry.time
            }

            if case .beat(let beat) = entry.event {
                if beat == shown {
                    hidden = (beat, seconds)
                } else {
                    rows.append(Row(seconds: seconds, text: beat.text))
                    shown = beat
                    hidden = nil
                }
            } else {
                rows.append(Row(seconds: seconds, text: entry.event.text))
            }
        }
        if let hidden {
            let row = Row(seconds: hidden.seconds, text: "Last beat: \(hidden.beat.text)")
            let place = rows.firstIndex { $0.seconds > row.seconds } ?? rows.endIndex
            rows.insert(row, at: place)
        }
    }
}

extension Beat {
    var text: String {
        let place =
            switch state {
            case .active: "in front"
            case .inactive: "in front, inactive"
            case .background: "in background"
            }
        let data = protectedDataAvailable ? "data open" : "data locked"
        return "\(place), \(data), loop \(loopRuns ? "running" : "not running")"
    }
}

extension Event {
    var text: String {
        switch self {
        case .trialStarted: "New trial"
        case .launched: "App process launched"
        case .screenConnected: "Screen opened"
        case .startRequested(let by): "Start: \(by.text)"
        case .stopRequested(let by): "Stop: \(by.text)"
        case .soundStarted(let after): String(format: "Sound started after %.2f s", after)
        case .alreadyPlaying: "Already playing, no second sound"
        case .failed(let step, let code): "FAILED at \(step.rawValue), code \(code)"
        case .soundStopped(let cause): "Sound stopped: \(cause.text)"
        case .routeChanged(let reason): "Audio route changed (reason \(reason))"
        case .interruptionBegan(let reason): "Interruption began (reason \(reason))"
        case .interruptionEnded: "Interruption ended"
        case .protectedDataClosing: "LOCK SEEN (data closing)"
        case .protectedDataOpened: "Unlock seen (data open)"
        case .beat(let beat): beat.text
        }
    }
}

extension Requester {
    var text: String {
        switch self {
        case .appIntent: "intent in the app"
        case .packageIntent: "intent in the package"
        case .button: "button"
        }
    }
}

extension StopCause {
    var text: String {
        switch self {
        case .stopIntent: "Stop intent"
        case .button: "Stop button"
        case .outputUnplugged: "earbuds unplugged"
        case .interruption: "interruption"
        case .mediaServicesReset: "iOS reset its audio"
        case .restart: "replaced by a new start"
        case .timeLimit: "our time limit"
        case .playerStopped: "the player stopped by itself"
        }
    }
}
