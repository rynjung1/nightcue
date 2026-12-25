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
    public static let widgetAnswers = ["Widget says extension", "Widget says nothing"]

    /// Nil when all is done.
    public private(set) var step: Step?
    /// Counted from 0.
    public private(set) var number = 0
    public private(set) var answer: String?
    public private(set) var unlockAnswer: String?
    public private(set) var widgetAnswer: String?
    /// The actions that this app noted since the step before.
    public private(set) var noted: [Line] = []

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
                if case .next(let step) = event { done.insert(step) }
                (answer, unlockAnswer, widgetAnswer) = (nil, nil, nil)
                begin = index + 1
            }
        }
        number = Step.all.firstIndex { !done.contains($0.id) } ?? Step.all.count
        step = number < Step.all.count ? Step.all[number] : nil
        noted = Line.all(from: Array(notes[begin...])).filter { $0.action != nil }
    }

    /// The last time that the app noted the action of this step.
    private var tested: Line? { noted.last { $0.action == step?.action } }

    /// Whether only the widget can tell where the action ran.
    public var needsWidget: Bool { step?.action != nil && tested == nil }

    /// Why the step proves nothing, if so.
    public var problem: String? {
        guard let step, let around = tested?.around else {
            return answer == "No"
                ? "Stop here and tell Claude. The other steps would prove nothing now." : nil
        }
        if step.isAppClosed && !around.startedTheApp {
            return "This app was still running. Do the step again, and swipe it away first."
        }
        if step.isLocked && around.lock != .locked {
            return "The phone was not locked yet, or only just. Do the step again and wait longer."
        }
        return nil
    }

    public var isComplete: Bool {
        guard let step, answer != nil, step.question.answers.first == answer || step.id != "listed"
        else { return false }
        return (!step.isLocked || unlockAnswer != nil) && (!needsWidget || widgetAnswer != nil)
    }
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
