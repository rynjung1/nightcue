import Foundation
import NightcueCore
import NightcueSessions
import Testing

private let minute = 60.0
private let hour = 3_600.0

private func session(
    _ app: StudyApp = .googleDocs, from start: Date, minutes: Double?, confirmed: Bool = true,
    subject: SubjectID? = nil, subjectConfirmed: Bool = false
) -> StudySession {
    StudySession(
        id: UUID(), app: app, subjectID: subject, subjectConfirmed: subjectConfirmed, mode: .alone,
        start: start, end: minutes.map { start + $0 * minute },
        endConfirmed: minutes != nil && confirmed)
}

@Suite struct SessionContinuationAcceptanceTests {
    private let nine = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func theSameAppWithinTwoMinutesContinues() {
        let one = session(from: nine, minutes: 30)
        func continued(_ app: StudyApp, _ seconds: Double) -> UUID? {
            SessionRules.sessionToContinue(app: app, at: nine + 30 * minute + seconds, in: [one])?
                .id
        }
        #expect(continued(.googleDocs, 0) == one.id)
        #expect(continued(.googleDocs, 120) == one.id)
        #expect(continued(.googleDocs, 120.5) == nil)
        #expect(continued(.googleDocs, -1) == nil)
        #expect(continued(.quizlet, 1) == nil)
    }

    /// Else the loop could come back again and again without a limit.
    @Test func aSessionThatReachedTheLimitNeverContinues() {
        for confirmed in [false, true] {
            let full = session(from: nine, minutes: 120, confirmed: confirmed)
            #expect(
                SessionRules.sessionToContinue(
                    app: .googleDocs, at: nine + 120 * minute + 1, in: [full]) == nil)
        }
        let almost = session(from: nine, minutes: 119.5)
        let found = SessionRules.sessionToContinue(
            app: .googleDocs, at: nine + 120 * minute - 1, in: [almost])
        #expect(found?.id == almost.id)
        // The two hours count from the start, so there is nothing left of them.
        #expect(
            SessionRules.sessionToContinue(app: .googleDocs, at: nine + 120 * minute, in: [almost])
                == nil)
    }

    /// Continuing the older one would count the minutes of the other twice.
    @Test func aSessionInBetweenEndsTheChance() {
        let docs = session(from: nine, minutes: 30)
        let cards = session(.quizlet, from: nine + 30 * minute + 10, minutes: 1)
        for all in [[docs, cards], [cards, docs]] {
            #expect(
                SessionRules.sessionToContinue(
                    app: .googleDocs, at: nine + 31 * minute + 20, in: all) == nil)
        }
    }

    @Test func aSessionWithoutAnEndIsNotContinued() {
        let running = session(from: nine, minutes: nil)
        #expect(
            SessionRules.sessionToContinue(app: .googleDocs, at: nine + 60, in: [running]) == nil)
    }
}

@Suite struct SessionOverviewAcceptanceTests {
    private let four = Date(timeIntervalSince1970: 1_700_000_000)

    private func overview(
        _ sessions: [StudySession], now: Date, playing: UUID? = nil, silent: Set<UUID> = []
    ) -> SessionOverview {
        SessionOverview(
            of: sessions, from: four, to: four + 24 * hour, now: now, playing: playing,
            silent: silent)
    }

    @Test func onlyConfirmedEndsFromFiveMinutesAreUsable() {
        let four59 = session(from: four, minutes: 4.99)
        let five = session(from: four + hour, minutes: 5)
        let estimated = session(from: four + 2 * hour, minutes: 60, confirmed: false)
        let shortEstimate = session(from: four + 4 * hour, minutes: 1, confirmed: false)
        let before = session(from: four - 1, minutes: 30)
        let after = session(from: four + 24 * hour, minutes: 30)
        let guessed = session(from: four + 5 * hour, minutes: 30, subject: UUID())
        let found = overview(
            [guessed, after, five, shortEstimate, four59, before, estimated], now: four + 48 * hour)
        #expect(found.usable == [five, guessed])
        #expect(found.needsEnd == [estimated, shortEstimate])
        #expect(found.running == nil)
    }

    /// The loop stopped unseen, for example because the earbuds were pulled out.
    @Test func aSessionWhoseLoopIsGoneNeedsAnEndWhateverTheRange() {
        let lost = session(from: four - 30 * hour, minutes: nil)
        let recent = session(from: four + hour, minutes: nil)
        let found = overview([recent, lost], now: four + hour + 60)
        #expect(found.needsEnd == [lost, recent])
        #expect(found.running == nil)
        #expect(found.usable.isEmpty)
    }

    @Test func runningIsWithSoundSilentOrAwayFromThePhoneForLessThanTwoHours() {
        let docs = session(from: four + hour, minutes: nil)
        let paper = session(.paper, from: four + hour, minutes: nil)
        // On the iPad: Ryan writes on, also after the loop was lost or iOS ended the app.
        let notes = session(.goodNotes, from: four + hour, minutes: nil)
        for (one, playing, silent) in [
            (docs, docs.id, []), (docs, nil, [docs.id]), (paper, nil, []),
            (notes, nil, []),
        ] as [(StudySession, UUID?, Set<UUID>)] {
            let within = overview(
                [one], now: one.start + 2 * hour - 1, playing: playing, silent: silent)
            #expect(within.running == one)
            #expect(within.needsEnd.isEmpty)
            for late in [0, 1, 20 * hour] {
                let over = overview(
                    [one], now: one.start + 2 * hour + late, playing: playing, silent: silent)
                #expect(over.running == nil)
                #expect(over.needsEnd == [one])
            }
        }
    }

    @Test func onlyTheLatestCanBeRunning() {
        let paper = session(.paper, from: four + hour, minutes: nil)
        let docs = session(from: four + hour + 60, minutes: nil)
        let found = overview([docs, paper], now: four + hour + 120, playing: docs.id)
        #expect(found.running == docs)
        #expect(found.needsEnd == [paper])
    }

    @Test func aRunningSessionFromBeforeTheRangeIsStillReturned() {
        let paper = session(.paper, from: four - 60, minutes: nil)
        #expect(overview([paper], now: four + 60).running == paper)
    }
}

@Suite struct SubjectGuessAcceptanceTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto") ?? .gmt
        return calendar
    }

    /// Wednesday, 2026-11-04, a made-up day of classes.
    private func wednesday(_ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: 11, day: 4, hour: hour, minute: minute)))
    }

    private func subject(
        _ apps: Set<StudyApp> = [], _ slots: [WeeklySlot] = []
    ) -> Subject {
        Subject(
            id: UUID(), name: "Made up", signatureID: SignatureID(rawValue: "sig-01"),
            studyApps: apps, schedule: slots)
    }

    private func guess(
        _ app: StudyApp, at time: Date, _ subjects: [Subject], _ sessions: [StudySession] = []
    ) -> SubjectID? {
        SubjectGuess.subject(
            for: app, at: time, subjects: subjects, sessions: sessions, calendar: calendar)
    }

    private let tenToEleven = WeeklySlot(weekday: 4, startMinute: 600, endMinute: 660)

    @Test func aClassTimeWinsOverTheLastSubject() throws {
        let (math, art) = (subject([], [tenToEleven]), subject())
        let last = session(
            from: try wednesday(8), minutes: 30, subject: art.id, subjectConfirmed: true)
        let all = [art, math]
        #expect(guess(.googleDocs, at: try wednesday(10), all, [last]) == math.id)
        #expect(guess(.googleDocs, at: try wednesday(10, 59), all, [last]) == math.id)
        #expect(guess(.googleDocs, at: try wednesday(11), all, [last]) == art.id)
        #expect(guess(.googleDocs, at: try wednesday(9, 59), all, [last]) == art.id)
        #expect(guess(.googleDocs, at: try wednesday(10) + 24 * hour, all, [last]) == art.id)
    }

    /// Class times are those of the clock on the wall, also after the clocks change.
    @Test func classTimesFollowTheLocalClock() throws {
        let math = subject([], [tenToEleven])
        for (month, day) in [(10, 28), (11, 4)] {
            let ten = try #require(
                calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 10)))
            #expect(guess(.quizlet, at: ten, [math]) == math.id)
            #expect(guess(.quizlet, at: ten - 1, [math]) == nil)
        }
    }

    @Test func twoClassesAtOnceAreToldApartByTheAppThenByTheLastSubject() throws {
        let math = subject([.googleDocs], [tenToEleven])
        let art = subject([.quizlet], [tenToEleven])
        let law = subject([.quizlet], [tenToEleven])
        let ten = try wednesday(10)
        #expect(guess(.googleDocs, at: ten, [art, math]) == math.id)
        #expect(guess(.quizlet, at: ten, [art, law, math]) == nil)
        let last = session(
            .quizlet, from: ten - hour, minutes: 30, subject: law.id, subjectConfirmed: true)
        #expect(guess(.quizlet, at: ten, [art, law, math], [last]) == law.id)
    }

    @Test func theLastSubjectIsConfirmedForThisAppAndStillThere() throws {
        let (math, art, gone) = (subject(), subject(), subject())
        let now = try wednesday(20)
        let sessions = [
            session(from: now - 1 * hour, minutes: 30, subject: art.id),
            session(from: now - 2 * hour, minutes: 30, subject: gone.id, subjectConfirmed: true),
            session(from: now - 5 * hour, minutes: 30, subject: art.id, subjectConfirmed: true),
            session(from: now - 3 * hour, minutes: 30, subject: math.id, subjectConfirmed: true),
            session(
                .quizlet, from: now - 0.5 * hour, minutes: 5, subject: art.id,
                subjectConfirmed: true),
        ]
        #expect(guess(.googleDocs, at: now, [math, art], sessions) == math.id)
        #expect(guess(.quizlet, at: now, [math, art], sessions) == art.id)
        #expect(guess(.paper, at: now, [math, art], sessions) == nil)
        #expect(guess(.googleDocs, at: now, [], sessions) == nil)
    }

    @Test func aSlotThatEndsBeforeItStartsMatchesNothing() throws {
        let math = subject([], [WeeklySlot(weekday: 4, startMinute: 660, endMinute: 600)])
        for hour in [9, 10, 11, 12] {
            #expect(guess(.quizlet, at: try wednesday(hour, 30), [math]) == nil)
        }
    }
}
