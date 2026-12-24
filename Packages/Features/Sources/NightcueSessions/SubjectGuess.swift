import Foundation
import NightcueCore

/// Guesses what Ryan studies. It is only ever a guess: they can change it.
public enum SubjectGuess {
    /// The subject whose class is on, else the one last confirmed for this app, else nil.
    ///
    /// If several classes are on, those of subjects studied in this app are left, or all if there is
    /// none; among them the one last confirmed for this app wins, else nothing is guessed.
    ///
    /// - Parameters:
    ///   - app: The app that was opened.
    ///   - time: When it was opened.
    ///   - subjects: The subjects there are now.
    ///   - sessions: Earlier sessions, in any order.
    ///   - calendar: Has the time zone for the class times, which follow the clock on the wall.
    public static func subject(
        for app: StudyApp, at time: Date, subjects: [Subject], sessions: [StudySession],
        calendar: Calendar
    ) -> SubjectID? {
        let inClass = subjects.filter { hasClass($0, at: time, calendar: calendar) }
        if inClass.isEmpty { return lastConfirmed(for: app, among: subjects, in: sessions) }
        let studiedHere = inClass.filter { $0.studyApps.contains(app) }
        let left = studiedHere.isEmpty ? inClass : studiedHere
        return left.count == 1
            ? left.first?.id : lastConfirmed(for: app, among: left, in: sessions)
    }

    private static func hasClass(_ subject: Subject, at time: Date, calendar: Calendar) -> Bool {
        // A calendar has no answer for a time that isn't a number or is endlessly far away.
        guard time > .distantPast, time < .distantFuture else { return false }
        let now = calendar.dateComponents([.weekday, .hour, .minute], from: time)
        guard let weekday = now.weekday, let hour = now.hour, let minute = now.minute else {
            return false
        }
        let minutes = hour * 60 + minute
        return subject.schedule.contains {
            $0.weekday == weekday && $0.startMinute <= minutes && minutes < $0.endMinute
        }
    }

    private static func lastConfirmed(
        for app: StudyApp, among subjects: [Subject], in sessions: [StudySession]
    ) -> SubjectID? {
        let ids = Set(subjects.map(\.id))
        return sessions.filter { session in
            session.app == app && session.subjectConfirmed
                && session.subjectID.map(ids.contains) == true
        }
        .max(by: StudySession.startsEarlier)?.subjectID
    }
}
