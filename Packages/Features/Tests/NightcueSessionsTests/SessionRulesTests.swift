import Foundation
import NightcueCore
import Testing

@testable import NightcueSessions

private let monday = Date(timeIntervalSinceReferenceDate: 700_000_000)
private let notANumber = Date(timeIntervalSinceReferenceDate: .nan)
private let endless = Date(timeIntervalSinceReferenceDate: .infinity)

private func session(
    _ app: StudyApp = .quizlet, from start: Date, to end: Date?, confirmed: Bool = true,
    subject: SubjectID? = nil, subjectConfirmed: Bool = true
) -> StudySession {
    StudySession(
        id: UUID(), app: app, subjectID: subject, subjectConfirmed: subjectConfirmed,
        mode: .overMusic, start: start, end: end, endConfirmed: end != nil && confirmed)
}

@Suite struct SessionRulesTests {
    @Test func theThreeLengths() {
        #expect(SessionRules.shortestThatCounts == 300)
        #expect(SessionRules.longestBreak == 120)
        #expect(SessionRules.limit == 7_200)
    }

    // MARK: Continuing

    private func continued(_ sessions: [StudySession], at time: Date) -> UUID? {
        SessionRules.sessionToContinue(app: .quizlet, at: time, in: sessions)?.id
    }

    @Test func theOrderOfTheInputDoesNotMatter() {
        let old = session(from: monday, to: monday + 60)
        let older = session(.paper, from: monday - 900, to: monday - 600)
        let last = session(from: monday + 100, to: monday + 400, confirmed: false)
        for _ in 0..<10 {
            #expect(continued([old, older, last].shuffled(), at: monday + 450) == last.id)
        }
    }

    @Test func oneThatBeganAtTheSameMomentAndStillRunsEndsTheChance() {
        let ended = session(from: monday, to: monday + 60)
        let running = session(.paper, from: monday, to: nil)
        for all in [[ended, running], [running, ended]] {
            #expect(continued(all, at: monday + 70) == nil)
        }
    }

    @Test func aClockThatGoesBackContinuesNothing() {
        let one = session(from: monday, to: monday + 600)
        for back in [0.001, 300, 600, 700, 86_400] {
            #expect(continued([one], at: monday + 600 - back) == nil)
        }
        // One that ends before it starts, as after a clock was set back.
        #expect(continued([session(from: monday, to: monday - 60)], at: monday - 50) == nil)
    }

    @Test func oddTimesContinueNothing() {
        #expect(continued([], at: monday) == nil)
        let one = session(from: monday, to: monday + 600)
        for time in [notANumber, endless, .distantPast, .distantFuture] {
            #expect(continued([one], at: time) == nil)
        }
        for (start, end) in [
            (notANumber, monday), (monday, notANumber), (notANumber, notANumber),
            (-1 * endless, monday), (monday, endless), (endless, endless),
        ] {
            #expect(continued([session(from: start, to: end)], at: monday + 1) == nil)
        }
        // A start that isn't a number counts as long ago, so it is not in between.
        let odd = session(.paper, from: notANumber, to: nil)
        #expect(continued([odd, one], at: monday + 601) == one.id)
        #expect(continued([one, odd], at: monday + 601) == one.id)
    }

    // MARK: Overview

    private func overview(
        _ sessions: [StudySession], from: Date = monday, to: Date = monday + 86_400, now: Date,
        playing: UUID? = nil, silent: Set<UUID> = []
    ) -> SessionOverview {
        SessionOverview(
            of: sessions, from: from, to: to, now: now, playing: playing, silent: silent)
    }

    @Test func theOverviewDoesNotDependOnTheOrder() {
        let start = monday + 3_600
        let twins = (0..<4).map { _ in session(from: start, to: start + 400) }
        let guesses = (0..<4).map { _ in session(from: start, to: start + 30, confirmed: false) }
        let open = (0..<4).map { _ in session(.paper, from: start, to: nil) }
        let all = twins + guesses + open
        let first = overview(all, now: start + 60)
        #expect(Set(first.usable) == Set(twins))
        #expect(first.running.map(open.contains) == true)
        #expect(first.needsEnd.count == 7)
        for _ in 0..<20 { #expect(overview(all.shuffled(), now: start + 60) == first) }
    }

    /// Each session is in one place at most, or its minutes could count twice.
    @Test func noSessionIsInTwoPlaces() {
        var all: [StudySession] = []
        for app in [StudyApp.paper, .googleDocs] {
            for start in stride(from: -7_200.0, through: 90_000, by: 1_800) {
                for length in [nil, 0, 299.9, 300, 8_000] {
                    for confirmed in [false, true] {
                        let from = monday + start
                        all.append(
                            session(
                                app, from: from, to: length.map { from + $0 }, confirmed: confirmed)
                        )
                    }
                }
            }
        }
        let found = overview(
            all, now: monday + 7_300, silent: Set(all.filter { $0.end == nil }.map(\.id)))
        let places = found.usable + found.needsEnd + [found.running].compactMap { $0 }
        #expect(Set(places.map(\.id)).count == places.count)
        #expect(found.running != nil)
        #expect(found.usable.allSatisfy { $0.endConfirmed && $0.end != nil })
        // Every one without an end that begins before the range is over is found.
        let open = all.filter { $0.end == nil && $0.start < monday + 86_400 }
        #expect(open.allSatisfy(places.contains))
    }

    @Test func theEdgesOfTheRange() {
        let first = session(from: monday, to: monday + 300)
        let last = session(from: monday + 86_399, to: monday + 90_000)
        let next = session(from: monday + 86_400, to: nil)
        let estimate = session(from: monday - 1, to: monday + 900, confirmed: false)
        let found = overview([next, last, estimate, first], now: monday + 86_401, playing: next.id)
        #expect(found.usable == [first, last])
        #expect(found.needsEnd.isEmpty)
        #expect(found.running == nil)
    }

    /// The clock was set back, so the session starts in the future. It isn't 2 hours old.
    @Test func aClockThatGoesBackKeepsTheSessionRunning() {
        let one = session(from: monday + 600, to: nil)
        let found = overview([one], now: monday + 590, playing: one.id)
        #expect(found.running == one)
        #expect(found.needsEnd.isEmpty)
    }

    @Test func oddTimesAreNeverRunningOrUsable() {
        for start in [notANumber, -1 * endless] {
            let open = session(.paper, from: start, to: nil)
            let ended = session(from: start, to: monday)
            let found = overview(
                [open, ended], from: -1 * endless, now: monday, playing: open.id, silent: [open.id])
            #expect(found.running == nil)
            #expect(found.usable.isEmpty)
            #expect(found.needsEnd.map(\.id) == [open.id])
        }
        let paper = session(.paper, from: monday, to: nil)
        for now in [notANumber, endless] {
            let found = overview([paper], now: now, playing: paper.id)
            #expect(found.running == nil)
            #expect(found.needsEnd == [paper])
        }
        for end in [notANumber, endless] {
            #expect(overview([session(from: monday, to: end)], now: monday).usable.isEmpty)
        }
    }

    // MARK: The guess

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func subject(_ apps: Set<StudyApp> = [], _ slots: [WeeklySlot] = []) -> Subject {
        Subject(
            id: UUID(), name: "Made up", signatureID: SignatureID(rawValue: "sig-02"),
            studyApps: apps, schedule: slots)
    }

    /// A slot around `time`, in the weekday and minutes of the calendar.
    private func slot(at time: Date, _ calendar: Calendar) -> WeeklySlot {
        let now = calendar.dateComponents([.weekday, .hour, .minute], from: time)
        let minute = (now.hour ?? 0) * 60 + (now.minute ?? 0)
        return WeeklySlot(
            weekday: now.weekday ?? 0, startMinute: minute, endMinute: minute + 1)
    }

    @Test func theSameMomentIsAnotherClassTimeInAnotherZone() throws {
        var tokyo = utc
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let one = subject([], [slot(at: monday, utc)])
        func guess(_ calendar: Calendar) -> SubjectID? {
            SubjectGuess.subject(
                for: .paper, at: monday, subjects: [one], sessions: [], calendar: calendar)
        }
        #expect(guess(utc) == one.id)
        #expect(guess(tokyo) == nil)
    }

    @Test func classesAtOnceOfWhichNoneIsMarkedForTheApp() {
        let now = slot(at: monday, utc)
        let (one, two) = (subject([], [now]), subject([.quizlet], [now]))
        let free = subject([.paper])
        let sessions = [
            session(.paper, from: monday - 300, to: monday - 200, subject: free.id),
            session(.paper, from: monday - 900, to: monday - 800, subject: two.id),
            session(.paper, from: monday - 1_900, to: monday - 1_800, subject: one.id),
            session(
                .paper, from: monday - 100, to: monday - 50, subject: one.id,
                subjectConfirmed: false),
        ]
        for _ in 0..<10 {
            let found = SubjectGuess.subject(
                for: .paper, at: monday, subjects: [one, two, free].shuffled(),
                sessions: sessions.shuffled(), calendar: utc)
            #expect(found == two.id)
        }
        let none = SubjectGuess.subject(
            for: .paper, at: monday, subjects: [one, two, free], sessions: [], calendar: utc)
        #expect(none == nil)
    }

    @Test func oddTimesHaveNoClass() {
        let whole = (1...7).map { WeeklySlot(weekday: $0, startMinute: 0, endMinute: 1_440) }
        let one = subject([], whole)
        func guess(at time: Date) -> SubjectID? {
            SubjectGuess.subject(
                for: .paper, at: time, subjects: [one], sessions: [], calendar: utc)
        }
        #expect(guess(at: monday) == one.id)
        for time in [notANumber, endless, -1 * endless, .distantPast, .distantFuture] {
            #expect(guess(at: time) == nil)
        }
    }
}

/// The date with its number of seconds multiplied, to write the endless past.
private func * (factor: Double, date: Date) -> Date {
    Date(timeIntervalSinceReferenceDate: factor * date.timeIntervalSinceReferenceDate)
}
