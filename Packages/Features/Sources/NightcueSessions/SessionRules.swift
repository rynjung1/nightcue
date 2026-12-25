import Foundation
import NightcueCore

/// The lengths that the rules about study sessions share, and the rule for continuing one.
///
/// Times are compared as numbers of seconds, never as dates: for a `Date`, "at or after" means "not
/// before", which a time that isn't a number passes.
public enum SessionRules {
    /// A shorter session is kept, but doesn't count. Exactly this long counts.
    public static let shortestThatCounts: TimeInterval = 5 * 60
    /// The longest time away after which the same session goes on. Exactly this long still does.
    public static let longestBreak: TimeInterval = 2 * 60
    /// Every session is over at this age, for the time being. Exactly this old is over.
    public static let limit: TimeInterval = 2 * 60 * 60

    /// The session that goes on when `app` is opened at `time`; nil if a new one starts.
    ///
    /// Only the session that starts last can go on: with another in between, its minutes would count
    /// twice. It keeps its 2 hours, which count from its start.
    ///
    /// - Parameter sessions: In any order. Leave none out that may lie in between.
    public static func sessionToContinue(
        app: StudyApp, at time: Date, in sessions: [StudySession]
    ) -> StudySession? {
        guard let last = sessions.max(by: StudySession.startsEarlier), last.app == app,
            let end = last.end,
            (0..<limit).contains(end.timeIntervalSince(last.start)),
            (0...longestBreak).contains(time.timeIntervalSince(end)),
            time.timeIntervalSince(last.start) < limit
        else { return nil }
        return last
    }
}

extension StudyApp {
    /// Whether it is studied away from this phone, which may then be locked meanwhile. Such a
    /// session goes on also when no sound is playing. The one place that says so.
    var isAwayFromPhone: Bool { self == .paper || self == .goodNotes }
}

extension StudySession {
    /// The start in seconds, for sorting and for ranges. A start that isn't a number counts as the
    /// distant past, as in the store.
    var startSeconds: TimeInterval {
        let seconds = start.timeIntervalSinceReferenceDate
        return seconds.isNaN ? Date.distantPast.timeIntervalSinceReferenceDate : seconds
    }

    /// The one order of sessions: by start, then those without an end last, then by id. So a result
    /// never depends on the order of the input.
    static func startsEarlier(_ one: StudySession, _ other: StudySession) -> Bool {
        func key(_ session: StudySession) -> (TimeInterval, Int, String) {
            (session.startSeconds, session.end == nil ? 1 : 0, session.id.uuidString)
        }
        return key(one) < key(other)
    }
}
