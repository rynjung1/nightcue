import AppIntents
import NightcueCore

/// The study apps to choose from in an action. Not the flashcards in Nightcue, which start and stop
/// their session themselves.
///
/// Shortcuts keeps the raw value of a choice in what Ryan has set up, so none may ever change.
public enum StudyAppChoice: String, AppEnum {
    case goodNotes, googleDocs, quizlet, paper

    // These have to be written out: Xcode reads them from the source, not from the running app.
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Study App"
    public static let caseDisplayRepresentations: [StudyAppChoice: DisplayRepresentation] = [
        .goodNotes: "GoodNotes",
        .googleDocs: "Google Docs",
        .quizlet: "Quizlet",
        .paper: "Paper",
    ]

    /// The study app as the rest of Nightcue knows it.
    public var app: StudyApp {
        switch self {
        case .goodNotes: .goodNotes
        case .googleDocs: .googleDocs
        case .quizlet: .quizlet
        case .paper: .paper
        }
    }
}
