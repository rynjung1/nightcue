import Foundation

/// The notes as they are shown: one line for each action.
public struct Line: Identifiable, Equatable, Sendable {
    /// The place in the list.
    public let id: Int
    public let time: Date
    /// Without the time.
    public let text: String
    /// Nil if it was no action.
    var action: Action?
    var around: Surroundings?
    var outcome: Outcome?

    /// Oldest first.
    public static func all(from notes: [Note]) -> [Line] {
        var outcomes: [UUID: Outcome] = [:]
        for note in notes {
            if case .did(let id, let outcome) = note.event { outcomes[id] = outcome }
        }
        return notes.enumerated().compactMap { index, note in
            switch note.event {
            case .ran(let action, let id, let around):
                Line(
                    id: index, time: note.time,
                    text: "\(action.rawValue) in \(around.text), "
                        + (outcomes[id]?.text ?? "ended before it was done"),
                    action: action, around: around, outcome: outcomes[id])
            case .did: nil
            case .byHand(let outcome):
                Line(id: index, time: note.time, text: "Checklist button: \(outcome.text)")
            case .ended(let end):
                Line(id: index, time: note.time, text: "Sound ended: \(end.text)")
            case .checklist(let event):
                event.text.map { Line(id: index, time: note.time, text: $0) }
            }
        }
    }
}

extension Surroundings {
    fileprivate var text: String {
        var parts = [process.text]
        if isFirst { parts.append("FIRST in this process") }
        if let secondsSinceInit {
            parts.append(
                "app init done \(secondsSinceInit.formatted(.number.precision(.fractionLength(1)))) s before"
            )
        } else if appInit == .notFinished {
            parts.append("app init NOT done")
        }
        parts.append(lock.text)
        return parts.joined(separator: ", ")
    }
}
extension ProcessKind {
    fileprivate var text: String {
        switch self {
        case .app: "the app"
        case .widgetExtension: "the extension"
        case .unknown: "an unknown process"
        }
    }
}
extension Lock {
    fileprivate var text: String {
        switch self {
        case .locked: "phone locked"
        case .open: "phone open or just locked"
        case .cannotTell: "can't tell if locked"
        }
    }
}
extension Outcome {
    fileprivate var text: String {
        switch self {
        case .started: "sound started"
        case .playsAlready: "sound was on already"
        case .stopped: "sound stopped"
        case .stoppedWhileStarting: "stopped while starting"
        case .nothingPlayed: "no sound was on"
        case .noHeadphones: "no headphones, no sound"
        case .failed: "sound failed to start"
        case .noSoundHere: "no sound here"
        }
    }
}
extension End {
    fileprivate var text: String {
        switch self {
        case .limit: "60 seconds over"
        case .headphonesGone: "headphones gone"
        case .interrupted: "interrupted by iOS"
        }
    }
}
