import NightcueCore

/// What Ryan sets up by hand, as steps to show. iOS doesn't tell the app whether it was done, so no
/// screen may say that something is set up.
///
/// The automations are for iOS 26 only; Apple describes another way for iOS 27. The steps were seen
/// in Shortcuts on the iOS 26.5 simulator, and a part of them on Ryan's iPhone. Choosing the app in
/// the action, and the steps for the AirPods, were not seen on any device yet.
public enum SetupGuide {
    /// The name of the action that starts a session. The intent must use this very text.
    public static let startActionTitle = "Start Study Session"
    /// The name of the action that stops a session. The intent must use this very text.
    public static let stopActionTitle = "Stop Study Session"

    /// One automation to create in Shortcuts on the iPhone.
    public struct Automation: Identifiable, Hashable, Sendable {
        /// What the study app does to run the automation.
        public enum Trigger: String, Hashable, Sendable {
            case opened, closed
        }

        /// What the automation does.
        public enum Action: String, Hashable, Sendable {
            case start, stop
        }

        /// The same in every version, for example "googleDocs-opened".
        public let id: String
        /// The study app that the automation watches.
        public let app: StudyApp
        /// When it runs.
        public let trigger: Trigger
        /// What it does.
        public let action: Action
        /// What to do, one thing at a time, in this order.
        public let steps: [String]
    }

    /// The automations for the study apps on the iPhone, in the order in which to create them.
    public static let automations: [Automation] = [
        automation(.googleDocs, named: "Google Docs", .opened),
        automation(.googleDocs, named: "Google Docs", .closed),
        automation(.quizlet, named: "Quizlet", .opened),
        automation(.quizlet, named: "Quizlet", .closed),
    ]

    /// To show beside the list of automations: Shortcuts keeps one that was left before the end.
    public static let unfinishedAutomation =
        "If the list in Shortcuts shows an automation with \"No actions\", it was never finished. "
        + "Delete it and create it again."

    /// Who needs the steps in ``airPodsOnIPad``. To show above them.
    public static let airPodsCondition =
        "Only if your AirPods switch between the iPhone and the iPad by themselves."

    /// Keeps the iPad from taking the AirPods while the iPhone plays the study sound. It is done on
    /// the iPad, and only needed for AirPods that switch between devices by themselves.
    public static let airPodsOnIPad: [String] = [
        "Put the AirPods in your ears and connect them to the iPad.",
        "On the iPad, open Settings and tap your AirPods.",
        "Tap Audio & Routing, if it is shown.",
        "Tap Connect to This iPad.",
        "Tap When Last Connected to This iPad.",
        "Before you study, connect the AirPods to the iPhone.",
    ]

    private static func automation(
        _ app: StudyApp, named name: String, _ trigger: Automation.Trigger
    ) -> Automation {
        let isOpened = trigger == .opened
        // Shortcuts begins with a checkmark at Is Opened only, and keeps it if Is Closed gets one.
        let triggers =
            isOpened
            ? ["Make sure Is Opened has a checkmark."]
            : [
                "Turn on Is Closed, so that it has a checkmark.",
                "Turn off Is Opened, so that it has no checkmark.",
            ]
        let title = isOpened ? startActionTitle : stopActionTitle
        return Automation(
            id: "\(app.rawValue)-\(trigger.rawValue)", app: app, trigger: trigger,
            action: isOpened ? .start : .stop,
            steps: [
                "Open Shortcuts on the iPhone and tap Automation at the bottom.",
                "Tap New Automation. If you already have one, tap the plus sign at the top instead.",
                "Search for App and tap it.",
                "Tap Choose, then tap \(name).",
                "Tap the blue checkmark at the top.",
            ] + triggers + [
                "Tap Run Immediately.",
                "Tap Next.",
                "Tap Create New Shortcut.",
                "Tap Search Actions, type \(title) and tap that action.",
                "In the action, tap Study App and choose \(name).",
                "Tap the blue checkmark at the top.",
            ])
    }
}
