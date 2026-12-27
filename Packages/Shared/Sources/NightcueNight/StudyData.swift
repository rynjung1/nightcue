import Foundation
import NightcueCore

/// What the ``NightCoordinator`` reads before a night, and where it saves the night's record.
public struct StudyData: Sendable {
    let settle: @Sendable () async throws -> Void
    private let usableSessions: @Sendable (Date, Date) async throws -> [StudySession]
    private let subjects: any SubjectStore
    let nights: any NightLogStore

    /// Creates the way to the data. Reads nothing.
    ///
    /// - Parameters:
    ///   - settle: Finishes a study session that still runs. Called with the study sound refused.
    ///   - usableSessions: Returns the sessions that start from the first date on and before the second one.
    ///   - subjects: Every subject.
    ///   - nights: The records of the nights. The coordinator reads the earlier ones and saves tonight's.
    public init(
        settle: @escaping @Sendable () async throws -> Void,
        usableSessions:
            @escaping @Sendable (_ from: Date, _ to: Date) async throws -> [StudySession],
        subjects: any SubjectStore, nights: any NightLogStore
    ) {
        self.settle = settle
        self.usableSessions = usableSessions
        self.subjects = subjects
        self.nights = nights
    }

    /// Everything that tonight is planned from.
    struct Reading {
        /// When this start is.
        var time: Date
        /// The sleep that this start belongs to: the last one that goes on, or a new one.
        var sleep: SleepStart
        /// The usable sessions of the study day that the sleep belongs to.
        var sessions: [StudySession]
        var subjects: [Subject]
        var history: [NightSummary]
        /// The record of this night so far, of this sleep or an earlier one in the same study day.
        var record: NightSummary?
        /// The record of this night was deleted, or may have been, so nobody knows how much cue time is left. Also
        /// true if its record was planned without cues.
        var isCueTimeLost: Bool
    }

    /// Reads all of it, or throws: a part that can't be read is never taken for an empty one.
    ///
    /// - Parameters:
    ///   - isUnreadable: Whether the sleep memory is there but can't be read. Then a night without a record may
    ///     have had one that was deleted.
    ///   - history: The earlier nights, oldest first. They can tell which sleep this is.
    func read(
        at time: Date, calendar: Calendar, remembered: SleepStart?, isUnreadable: Bool,
        history: [NightSummary]
    ) async throws -> Reading {
        var (sleep, day) = Self.sleep(
            at: time, calendar: calendar, remembered: remembered, history: history)
        let record = history.last { $0.plan.night == sleep.night }
        func isCueTimeLost() -> Bool {
            guard let removed = sleep.removedNight else { return false }
            let hasBegun = StudyDay(ofNight: removed, calendar: calendar).start <= time
            // A later one than this sleep's: the memory missed a sleep, and this may be that one.
            return day.contains(removed) || removed == sleep.night
                || (hasBegun && removed > sleep.night)
        }
        // Every night saves its record when it starts. If that of a remembered sleep isn't there, it was deleted
        // under a wrong date, or never got saved. Either way nobody knows what was used.
        let isRecordGone =
            remembered.map { last in
                (last.night == sleep.night || day.contains(last.night))
                    && !history.contains { $0.plan.night == last.night }
            } ?? false
        // A record that was planned without cues can be the one after a deletion, whose note was lost. It looks the
        // same if the user had set the cue time to 0. Then raising it counts from the next study day on. `>` is
        // false for a value that is no number.
        let mayBeGone = record.map { !($0.plan.maxCueTime > 0) } ?? isUnreadable
        if isRecordGone || mayBeGone, !isCueTimeLost() {
            // Also for the later starts, which find the memory and a record again.
            sleep.removedNight = sleep.night
        }
        let sessions = try await usableSessions(day.start, day.end)
        return Reading(
            time: time, sleep: sleep,
            sessions: sessions.filter {
                $0.end != nil && $0.endConfirmed && day.contains($0.start)
            },
            subjects: try await subjects.all(), history: history, record: record,
            isCueTimeLost: isCueTimeLost())
    }

    /// The sleep that a start at `time` belongs to, and the study day that it is planned from.
    static func sleep(
        at time: Date, calendar: Calendar, remembered: SleepStart?, history: [NightSummary]
    ) -> (sleep: SleepStart, day: StudyDay) {
        let today = StudyDay(containing: time, calendar: calendar)
        let day: StudyDay
        var sleep: SleepStart
        if let last = sleepThatGoesOn(
            at: time, today: today, remembered: remembered, history: history, calendar: calendar)
        {
            sleep = last
            // The day it began in, if that is remembered, also after 04:00 or a flight.
            day = StudyDay(of: last, calendar: calendar)
        } else {
            // The day of this moment. Only the date can come from an earlier sleep of the day, such as a nap,
            // so that both share a record. After travel, that date isn't 18:00 here.
            day = today
            let earlier = history.last { today.contains($0.plan.night) }?.plan.night
            let removed = remembered?.removedNight.flatMap { today.contains($0) ? $0 : nil }
            sleep = SleepStart(night: earlier ?? removed ?? today.night, start: time)
        }
        sleep.removedNight = remembered?.removedNight
        sleep.dayStart = day.start
        sleep.dayEnd = day.end
        return (sleep, day)
    }

    /// What has to be remembered before the record of `night` is deleted.
    ///
    /// - Parameters:
    ///   - isUnreadable: Whether the memory is there but can't be read.
    ///   - night: The record's `plan.night`. Nil, and a date in the future or more than 100 years ago, count as the
    ///   present night.
    static func removing(
        _ night: Date?, from remembered: SleepStart?, isUnreadable: Bool, at time: Date,
        calendar: Calendar
    ) -> SleepStart {
        func hasBegun(_ night: Date) -> Bool {
            // It comes from a damaged record. No calendar has to cope with one that is absurd or no number.
            abs(night.timeIntervalSince(time)) < 100 * 366 * 86_400
                && StudyDay(ofNight: night, calendar: calendar).start <= time
        }
        let today = StudyDay(containing: time, calendar: calendar)
        let present = sleepThatGoesOn(
            at: time, today: today, remembered: remembered, history: [], calendar: calendar)
        var removed = night.flatMap { hasBegun($0) ? $0 : nil } ?? present?.night ?? today.night
        // Only the latest one can still matter tonight.
        if let earlier = remembered?.removedNight, hasBegun(earlier) {
            removed = max(removed, earlier)
        }
        // Without a sleep to go with it, one so long ago that nothing goes on with it.
        var sleep = remembered ?? SleepStart(night: removed, start: .distantPast)
        sleep.removedNight = removed
        // What can't be read may name tonight, and is replaced now. So tonight has to go without cues in any case.
        if isUnreadable, !today.contains(removed),
            sleepThatGoesOn(
                at: time, today: today, remembered: sleep, history: [], calendar: calendar) == nil
        {
            sleep.removedNight = today.night
        }
        return sleep
    }

    /// The last sleep, if a start at `time` continues it.
    private static func sleepThatGoesOn(
        at time: Date, today: StudyDay, remembered: SleepStart?, history: [NightSummary],
        calendar: Calendar
    ) -> SleepStart? {
        func goesOn(_ sleep: SleepStart) -> Bool {
            let age = time.timeIntervalSince(sleep.start)
            guard age >= 0, age < 12 * 3_600 else { return false }
            // From 18:00 on, a nap of today is over. Otherwise its 12 hours would end in the middle of the
            // night. It is 18:00 here that counts, as after a flight its own `night` can lie before or after
            // bedtime. A sleep of the day before never gets this far: from its last moment, 04:00, to 18:00 is
            // more than 12 hours.
            return !(sleep.start < today.night && time >= today.night)
        }
        let removed = remembered?.removedNight
        // One in the future comes from a clock that was wrong. `<=` on dates would let in one that is no number.
        let remembered = remembered.flatMap {
            time.timeIntervalSince($0.start) >= 0 ? $0 : nil
        }
        if let remembered, goesOn(remembered) { return remembered }
        // A record that began after what is remembered: saving the memory failed that time.
        let recorded =
            history
            .map { SleepStart(night: $0.plan.night, start: $0.lightsOut) }
            .filter { $0.start > remembered?.start ?? .distantPast && goesOn($0) }
            .max { $0.start < $1.start }
        if let recorded { return recorded }
        // The same, but that record was deleted, and at most a nap before that night is remembered. When the
        // night began is unknown: at the latest at the end of its study day, and before 18:00 here. A start in the
        // study day of its date needs nothing from here: it takes that date anyway.
        guard let removed, remembered?.start ?? .distantPast < removed, removed < today.start,
            time < today.night,
            time < StudyDay(ofNight: removed, calendar: calendar).end + 12 * 3_600
        else { return nil }
        return SleepStart(night: removed, start: time)
    }
}
