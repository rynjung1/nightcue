import Foundation

/// Identifies a ``Subject``.
public typealias SubjectID = UUID

/// Names a signature sound, for example "sig-03".
public struct SignatureID: RawRepresentable, Hashable, Codable, Sendable {
    /// The sound's name, for example "sig-03".
    public var rawValue: String

    /// Creates an identifier from a sound's name.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// An app or place the user studies in.
public enum StudyApp: String, Codable, Sendable, CaseIterable {
    case goodNotes, googleDocs, quizlet, paper, inAppFlashcards
}

/// What the user hears while studying.
public enum ListeningMode: String, Codable, Sendable {
    /// Spotify or Apple Music keeps playing; the signature mixes on top.
    case overMusic
    /// Noise-cancelling headphones, no music.
    case alone
}

/// A weekly class time.
public struct WeeklySlot: Hashable, Codable, Sendable {
    /// 1 = Sunday ... 7 = Saturday (`Calendar` convention).
    public var weekday: Int
    /// Start, in minutes after local midnight.
    public var startMinute: Int
    /// End, in minutes after local midnight.
    public var endMinute: Int

    /// Creates a slot from its parts.
    public init(weekday: Int, startMinute: Int, endMinute: Int) {
        self.weekday = weekday
        self.startMinute = startMinute
        self.endMinute = endMinute
    }
}

/// Something the user studies, with its own signature sound.
public struct Subject: Identifiable, Hashable, Codable, Sendable {
    /// The subject's identity.
    public var id: SubjectID
    /// The display name, for example "MATH 239".
    public var name: String
    /// The sound unique to this subject.
    public var signatureID: SignatureID
    /// The apps this subject is studied in.
    public var studyApps: Set<StudyApp>
    /// Class times, used to guess the subject. Optional: may be empty.
    public var schedule: [WeeklySlot]

    /// Creates a subject from its parts.
    public init(
        id: SubjectID, name: String, signatureID: SignatureID, studyApps: Set<StudyApp>,
        schedule: [WeeklySlot]
    ) {
        self.id = id
        self.name = name
        self.signatureID = signatureID
        self.studyApps = studyApps
        self.schedule = schedule
    }
}

/// One stretch of studying.
public struct StudySession: Identifiable, Hashable, Codable, Sendable {
    /// The session's identity.
    public var id: UUID
    /// Where the user studied.
    public var app: StudyApp
    /// The subject studied; nil until guessed or confirmed.
    public var subjectID: SubjectID?
    /// Whether the subject was confirmed, not only guessed.
    public var subjectConfirmed: Bool
    /// What the user was listening to.
    public var mode: ListeningMode
    /// When the session started.
    public var start: Date
    /// When the session ended; nil while running.
    public var end: Date?
    /// Whether the end is certain. False while running and when the end is our estimate; true when
    /// the end was observed or the user gave it. A session counts for a plan or a report only with
    /// an ``end`` and with this true.
    public var endConfirmed: Bool

    /// Creates a session from its parts.
    public init(
        id: UUID, app: StudyApp, subjectID: SubjectID?, subjectConfirmed: Bool,
        mode: ListeningMode, start: Date, end: Date?, endConfirmed: Bool = false
    ) {
        self.id = id
        self.app = app
        self.subjectID = subjectID
        self.subjectConfirmed = subjectConfirmed
        self.mode = mode
        self.start = start
        self.end = end
        self.endConfirmed = endConfirmed
    }
}

/// The result of a self-check on one subject.
public struct SelfCheckScore: Hashable, Codable, Sendable {
    /// The subject checked.
    public var subjectID: SubjectID
    /// Start of the local day of the self-check.
    public var date: Date
    /// 0...1, share of practice problems correct.
    public var score: Double

    /// Creates a score from its parts.
    public init(subjectID: SubjectID, date: Date, score: Double) {
        self.subjectID = subjectID
        self.date = date
        self.score = score
    }
}
