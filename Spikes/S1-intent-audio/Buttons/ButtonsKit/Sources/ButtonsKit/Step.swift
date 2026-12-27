/// One step of the checklist, shown alone.
public struct Step: Identifiable, Sendable {
    /// What the step asks, with its answers.
    public enum Question: Sendable {
        case ready, listed, started, stopped
        /// No sound can be on, so there is nothing to hear.
        case silent

        public var answers: [String] {
            switch self {
            case .ready: ["Done"]
            case .listed: ["Yes, all three", "No"]
            case .started: ["Beat started", "It didn't", "Can't tell"]
            case .stopped: ["Beat stopped", "It didn't", "Can't tell"]
            case .silent: ["Stayed silent", "A beat came", "Can't tell"]
            }
        }
    }

    /// The same in every version, as the answers are kept with it.
    public let id: String
    public let title: String
    /// What to do, one thing at a time.
    public let what: [String]
    /// What should be heard.
    public var hear: String?
    public let question: Question
    /// The action that the step is about.
    var action: Action?
    /// Whether the app has to be closed before the action.
    var isAppClosed = false
    public var isLocked = false
    /// Whether the step needs the button that starts the beat, which is no action.
    public var needsBeat = false

    // MARK: The steps

    public static let all: [Step] =
        [getReady, listed]
        + [
            closed(.start, .widget), closed(.stopA, .widget),
            closed(.start, .control), closed(.stopA, .control),
            background(.start, .widget), background(.stopA, .widget),
            background(.start, .control), background(.stopA, .control),
            background(.stopB, .control),
            automatic(.start), automatic(.stopA), automatic(.stopB),
            lockedStart, lockedStop,
        ] + [cleanUp]

    private enum Place: String {
        case widget, control

        var name: String { self == .widget ? "the widget" : "Control Center" }
        func tap(_ action: Action) -> String {
            self == .widget
                ? "Tap \(action.rawValue) in the widget."
                : "Open Control Center and tap \(action.rawValue)."
        }
    }

    private static let beat = "A soft beat, higher than the one of S1."
    private static let onlyTheNote =
        "Nothing. Closing the app ends any beat, so only the note counts here."
    private static let stays = "Go to the Home Screen. Don't swipe this app away."
    private static let back = "Open this app again and answer."

    private static let getReady = Step(
        id: "ready", title: "Get ready",
        what: [
            "Disconnect every Bluetooth speaker. The app can't tell one from headphones.",
            "Put your headphones on, and tap Start the beat below. You hear a soft beat, for a minute at most.",
            "Add the large widget of Button trials to the Home Screen.",
            "Add Trial Start, Trial Stop A and Trial Stop B to Control Center.",
            "Close this app and open it from the Home Screen, not from Xcode.",
        ], hear: beat, question: .ready, needsBeat: true)

    private static let listed = Step(
        id: "listed", title: "Shortcuts knows the actions",
        what: [
            "Open Shortcuts and tap the plus sign.",
            "Tap Search Actions and type Trial.",
            "Look for Trial Start, Trial Stop A and Trial Stop B. Then leave without saving.",
        ], question: .listed)

    private static func closed(_ action: Action, _ place: Place) -> Step {
        let isStart = action == .start
        return Step(
            id: "closed-\(place.rawValue)-\(action.rawValue)",
            title: "App closed: \(action.rawValue) in \(place.name)",
            what: [
                "Open the app switcher and swipe this app away.", place.tap(action),
                isStart ? "Listen for a few seconds." : "Wait for a few seconds.", back,
            ], hear: isStart ? beat : onlyTheNote, question: isStart ? .started : .silent,
            action: action, isAppClosed: true)
    }

    private static func background(_ action: Action, _ place: Place) -> Step {
        let isStart = action == .start
        return Step(
            id: "background-\(place.rawValue)-\(action.rawValue)",
            title: "App in the background: \(action.rawValue) in \(place.name)",
            what: isStart
                ? [stays, place.tap(action), "Listen for a few seconds.", back]
                : [
                    "Tap Start the beat below.", stays, "Within 10 seconds: \(place.tap(action))",
                    back,
                ],
            hear: isStart ? beat : "The beat stops.", question: isStart ? .started : .stopped,
            action: action, needsBeat: !isStart)
    }

    private static let setup = [
        "Open Shortcuts and tap Automation at the bottom.",
        "Tap New Automation, or the plus sign if you have one already.",
        "Search for App and tap it. Never use a time of day or a Focus: it would run again later.",
        "Tap Choose, tap Calculator, then the blue checkmark.",
        "Make sure Is Opened has a checkmark. Tap Run Immediately, then Next.",
        "Tap Create New Shortcut, then Search Actions. Type Trial Start and tap it.",
        "Tap the blue checkmark.",
    ]

    private static func automatic(_ action: Action) -> Step {
        let isStart = action == .start
        let swap = [
            "In Shortcuts, open the automation for Calculator and remove its action.",
            "Add Trial \(action.rawValue) instead, and tap the blue checkmark.",
        ]
        let closeBoth = "In the app switcher, swipe Calculator away, and this app too."
        let closeCalculator = "Swipe Calculator away in the app switcher, but not this app."
        return Step(
            id: "automation-\(action.rawValue)",
            title:
                "Automation: \(action.rawValue), \(isStart ? "app closed" : "app in the background")",
            what: isStart
                ? setup + [
                    closeBoth, "Open Calculator from the Home Screen.", "Listen for a few seconds.",
                    back,
                ]
                : swap + [
                    closeCalculator, "Come back here and tap Start the beat below.",
                    "Within 10 seconds, open Calculator from the Home Screen.", back,
                ], hear: isStart ? beat : "The beat stops.",
            question: isStart ? .started : .stopped, action: action, isAppClosed: isStart,
            needsBeat: !isStart)
    }

    private static let lock = [
        "Lock the phone and wait for half a minute.",
        "Keep your face away from the phone and wake the screen. The padlock has to stay closed.",
    ]
    private static let unlock = "Unlock the phone, open this app again and answer."

    private static let lockedStart = Step(
        id: "locked-Start", title: "Phone locked: Start in Control Center",
        what: lock + [
            "Open Control Center and tap Start. Is the padlock still closed at that moment?",
            "Listen for a few seconds. If the phone asks to unlock, don't.", unlock,
        ], hear: beat, question: .started, action: .start, isLocked: true)

    private static let lockedStop = Step(
        id: "locked-Stop A", title: "Phone locked: Stop A in Control Center",
        what: lock + [
            "Open Control Center and tap Start.",
            "Within 10 seconds, tap Stop A, also if you hear no beat. Is the padlock still closed?",
            "If the phone asks to unlock, don't.", unlock,
        ], hear: "The beat stops.", question: .stopped, action: .stopA, isLocked: true)

    private static let cleanUp = Step(
        id: "clean", title: "Clean up today",
        what: [
            "Take pictures of the screen Answers and notes, and of the widget. Don't tap Clear notes.",
            "Delete the automation for Calculator in Shortcuts.",
            "Then delete this app. Its widget, its controls and all notes go with it.",
        ], question: .ready)
}
