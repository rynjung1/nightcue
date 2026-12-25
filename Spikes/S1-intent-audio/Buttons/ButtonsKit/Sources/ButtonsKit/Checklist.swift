import Foundation

/// How far Ryan is, worked out from the notes.
public struct Checklist: Sendable {
    /// What Ryan taps. It goes into the same list as the actions, so their order is known.
    public enum Event: Codable, Equatable, Sendable {
        case answered(step: String, String)
        /// Whether the locked phone asked to unlock.
        case askedToUnlock(step: String, String)
        case widgetSays(step: String, String)
        case again(step: String)
        case next(step: String)
    }

    public static let unlockAnswers = ["Yes", "No", "Can't tell"]
    public static let widgetAnswers = [
        "Widget says extension", "Nothing new in the widget", "Can't tell",
    ]
    /// For every step but the last, which says it itself.
    public static let stoppingEarly =
        "Stopping for today? Delete the Calculator automation if you made it, then this app."

    /// Nil when all is done.
    public private(set) var step: Step?
    /// Counted from 0.
    public private(set) var number = 0
    /// How often a step was done again, all in all.
    public private(set) var tries = 0
    public private(set) var answer: String?
    public private(set) var unlockAnswer: String?
    public private(set) var widgetAnswer: String?
    /// The actions that this app noted since the step began, the last time that it did.
    public private(set) var noted: [Line] = []
    /// What the last button for the beat did in this step.
    public private(set) var lastButton: Line?
    private var began: Date?
    /// Whether a beat was started in this step and didn't end by itself. A stop doesn't change it.
    private var hadBeat = false

    public init(notes: [Note]) {
        var done: Set<String> = []
        var begin = 0
        for (index, note) in notes.enumerated() {
            guard case .checklist(let event) = note.event else { continue }
            switch event {
            case .answered(_, let text): answer = text
            case .askedToUnlock(_, let text): unlockAnswer = text
            case .widgetSays(_, let text): widgetAnswer = text
            case .again, .next:
                if case .next(let step) = event { done.insert(step) } else { tries += 1 }
                (answer, unlockAnswer, widgetAnswer) = (nil, nil, nil)
                (begin, began) = (index + 1, note.time)
            }
        }
        number = Step.all.firstIndex { !done.contains($0.id) } ?? Step.all.count
        step = number < Step.all.count ? Step.all[number] : nil
        let current = Array(notes[begin...])
        let lines = Line.all(from: current)
        noted = lines.filter { $0.action != nil }
        for (index, note) in current.enumerated() {
            switch note.event {
            case .byHand(let outcome):
                lastButton = lines.first { $0.id == index }
                if outcome.isOn { hadBeat = true }
            case .did(_, let outcome): if outcome.isOn { hadBeat = true }
            case .ended: hadBeat = false
            case .ran, .checklist: break
            }
        }
    }

    /// Each time that the app noted the action of this step.
    private var tested: [Line] { noted.filter { $0.action == step?.action } }

    /// Asked if only the widget can tell where the action ran. The widget keeps old lines, so this says
    /// which one counts.
    public var widgetQuestion: String? {
        guard let action = step?.action, tested.isEmpty, let began else { return nil }
        let time = began.formatted(.dateTime.hour().minute().second())
        return """
            \(action.rawValue) is not noted in the app. Look at the top line of the widget. It counts only \
            if it says \(action.rawValue) and a time after \(time). If "Drawn" is earlier than your tap, \
            wait and look again.
            """
    }

    /// Why the step proves nothing, if so.
    public var problem: String? {
        guard let step, answer != nil else { return nil }
        if step.id == "listed" {
            return answer == "No"
                ? "Stop here and tell Claude. The other steps would prove nothing now." : nil
        }
        let around = tested.compactMap(\.around)
        if !around.isEmpty {
            let startedTheApp = around.contains(where: \.startedTheApp)
            if step.isAppClosed && !startedTheApp {
                return "This app was still running. Do the step again, and swipe it away first."
            }
            if !step.isAppClosed && !step.isLocked && startedTheApp {
                return
                    "This app was closed, not in the background. Do the step again, and don't swipe it away."
            }
            if step.isLocked && !around.contains(where: { $0.lock == .locked }) {
                return around.contains { $0.lock == .cannotTell }
                    ? "The app couldn't tell if the phone was locked. Do the step again."
                    : "The phone was not locked yet, or only just. Do the step again and wait longer."
            }
        }
        if step.question == .stopped {
            let hadSomethingToStop =
                tested.isEmpty ? hadBeat : tested.contains { $0.outcome != .nothingPlayed }
            if !hadSomethingToStop {
                return
                    "No beat was on any more for the stop, so this proves nothing. Do the step again, and be quicker."
            }
        }
        return nil
    }

    public var isComplete: Bool {
        guard let step, answer != nil, step.question.answers.first == answer || step.id != "listed"
        else { return false }
        return (!step.isLocked || unlockAnswer != nil)
            && (widgetQuestion == nil || widgetAnswer != nil)
    }
}

extension Outcome {
    /// Whether the sound was on after that.
    fileprivate var isOn: Bool { self == .started || self == .playsAlready }
}

extension Checklist.Event {
    /// Nil for one that needs no line.
    var text: String? {
        switch self {
        case .answered(let step, let text): "\(step): \(text)"
        case .askedToUnlock(let step, let text): "\(step), asked to unlock: \(text)"
        case .widgetSays(let step, let text): "\(step): \(text)"
        case .again(let step): "\(step): done again"
        case .next: nil
        }
    }
}

/// The sound for the buttons of the checklist. They are no actions, so that a note of an action always
/// comes from outside the app.
public enum Beat {
    @MainActor public static func start() async {
        await NoteLog.shared.add(.byHand(await LoopPlayer.shared.start()))
    }
    /// Notes nothing if there was no sound.
    @MainActor public static func stop() async {
        let outcome = LoopPlayer.shared.stop()
        if outcome != .nothingPlayed { await NoteLog.shared.add(.byHand(outcome)) }
    }
}
