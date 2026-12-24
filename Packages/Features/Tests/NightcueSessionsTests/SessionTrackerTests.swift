import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

@testable import NightcueSessions

private struct Refused: Error {}
private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let math = Subject(
    id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
    schedule: [])

/// Stores that count their calls together, and refuse some of them.
private actor Refusal {
    private(set) var calls: [String] = []
    private var refused: Set<Int> = []

    func refuse(_ number: Int?) { refuse(all: number.map { [$0] } ?? []) }
    func refuse(all numbers: Set<Int>) {
        calls = []
        refused = numbers
    }
    func pass(_ call: String) throws {
        calls.append(call)
        if refused.contains(calls.count) { throw Refused() }
    }
}

private struct RefusingSubjects: SubjectStore {
    let store: FakeSubjectStore
    let refusal: Refusal
    func all() async throws -> [Subject] {
        try await refusal.pass("subjects")
        return try await store.all()
    }
    func save(_ subject: Subject) async throws { try await store.save(subject) }
    func delete(_ id: SubjectID) async throws { try await store.delete(id) }
    func deleteAll() async throws { try await store.deleteAll() }
}

private struct RefusingSessions: StudySessionStore {
    let store: FakeStudySessionStore
    let refusal: Refusal
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await refusal.pass("begin")
        return try await store.begin(app: app, mode: mode, at: time)
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        try await refusal.pass("finish")
        try await store.finish(id, at: time, confirmed: confirmed)
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await refusal.pass("assign")
        try await store.assign(subject: subject, to: session, confirmed: confirmed)
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        let weeks = to.timeIntervalSince(from) / (7 * 86_400)
        try await refusal.pass(weeks == 12 ? "12 weeks" : weeks == 1 ? "a week" : "sessions")
        return try await store.sessions(from: from, to: to)
    }
    func deleteAll() async throws { try await store.deleteAll() }
}

private final class Rig: Sendable {
    let subjects = FakeSubjectStore(subjects: [math])
    let sessions: FakeStudySessionStore
    let refusal = Refusal()
    let player = FakeStudySoundPlayer()
    let clock = FakeClock(now: nine)
    let real = FakeClock(now: nine)
    let zero = ContinuousClock.now
    let tracker: SessionTracker

    init(_ others: [StudySession] = []) {
        let old = StudyApp.allCases.map {
            StudySession(
                id: UUID(), app: $0, subjectID: math.id, subjectConfirmed: true, mode: .alone,
                start: nine - 90_000, end: nine - 89_000, endConfirmed: true)
        }
        sessions = FakeStudySessionStore(sessions: old + others)
        tracker = Self.tracker(subjects, sessions, refusal, player, clock, real, zero)
    }

    private static func tracker(
        _ subjects: FakeSubjectStore, _ sessions: FakeStudySessionStore, _ refusal: Refusal,
        _ player: FakeStudySoundPlayer, _ clock: FakeClock, _ real: FakeClock,
        _ zero: ContinuousClock.Instant
    ) -> SessionTracker {
        SessionTracker(
            subjects: RefusingSubjects(store: subjects, refusal: refusal),
            sessions: RefusingSessions(store: sessions, refusal: refusal), player: player,
            clock: clock,
            uptime: { zero.advanced(by: .seconds(real.now.timeIntervalSince(nine))) },
            calendar: Calendar(identifier: .gregorian))
    }

    /// A tracker as after iOS ended the app: same stores, no memory.
    func relaunched() -> SessionTracker {
        player.stopByItself()
        return Self.tracker(subjects, sessions, refusal, player, clock, real, zero)
    }

    func pass(_ seconds: Double) {
        clock.advance(by: seconds)
        real.advance(by: seconds)
    }

    /// Checks after each of these times.
    func check(after times: Double...) async throws {
        for time in times {
            pass(time)
            try await tracker.check()
        }
    }

    func watch(minutes: Int) async throws {
        for _ in 0..<(minutes * 4) { try await check(after: 15) }
    }

    /// The sessions since nine o'clock, oldest first.
    func today() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }
    func only() async throws -> StudySession {
        let all = try await today()
        #expect(all.count == 1)
        return try #require(all.first)
    }
}

@Suite struct SessionTrackerTests {
    // MARK: When an end is certain

    @Test(arguments: [(60.0, true), (60.001, false)])
    func aMinuteBetweenChecksIsTheMost(gap: Double, isConfirmed: Bool) async throws {
        // The gap from the start, between two checks, and before the stop.
        for position in 0..<3 {
            let rig = Rig()
            try await rig.tracker.start(app: .googleDocs, mode: .alone)
            let gaps = (0..<3).map { $0 == position ? gap : 15 }
            try await rig.check(after: gaps[0], gaps[1])
            rig.pass(gaps[2])
            try await rig.tracker.stop(app: .googleDocs)
            let session = try await rig.only()
            #expect(session.endConfirmed == isConfirmed, "\(position)")
            let seen = nine + gaps.prefix(isConfirmed ? 3 : position).reduce(0, +)
            #expect(abs(try #require(session.end).timeIntervalSince(seen)) < 0.001, "\(position)")
        }
    }

    @Test(arguments: [(1.999, true), (2.0, false)])
    func twoSecondsOfSilenceAreTooLong(silence: Double, isConfirmed: Bool) async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .quizlet, mode: .alone)
        try await rig.check(after: 15)
        rig.player.switchHeadphones()
        try await rig.check(after: 1, silence)
        rig.player.resumeInOtherHeadphones()
        try await rig.check(after: 15, 15)
        try await rig.tracker.stop(app: .quizlet)
        let session = try await rig.only()
        #expect(session.endConfirmed == isConfirmed)
        // Not the look that found it silent, nor any after it.
        if !isConfirmed { #expect(session.end == nine + 15) }
    }

    @Test func changingHeadphonesTwiceIsNotOneLongSilence() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .quizlet, mode: .alone)
        for _ in 0..<2 {
            rig.player.switchHeadphones()
            try await rig.check(after: 1)
            rig.player.resumeInOtherHeadphones()
            try await rig.check(after: 15)
        }
        try await rig.tracker.stop(app: .quizlet)
        #expect(try await rig.only().endConfirmed)
    }

    @Test func aStopInSilenceIsNotCertain() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .quizlet, mode: .alone)
        try await rig.check(after: 15)
        rig.pass(10)
        rig.player.switchHeadphones()
        try await rig.tracker.stop(app: .quizlet)
        let session = try await rig.only()
        #expect(session.end == nine + 15 && !session.endConfirmed)
    }

    /// The first part had no sound, so a lock in it may have been missed.
    @Test func aContinuedSessionIsOnlyAsCertainAsItsFirstPart() async throws {
        for app in [StudyApp.googleDocs, .paper] {
            let rig = Rig()
            rig.player.failNext(with: Refused())
            try await rig.tracker.start(app: app, mode: .alone)
            try await rig.watch(minutes: 5)
            let again = try await rig.tracker.start(app: app, mode: .alone)
            #expect(rig.player.playing != nil)
            try await rig.watch(minutes: 5)
            try await rig.tracker.stop(app: app)
            let session = try await rig.only()
            #expect(session.id == again.id && session.endConfirmed == (app == .paper), "\(app)")
        }
    }

    @Test func aBreakInWhichTheAppWasEndedCostsNothing() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.watch(minutes: 5)
        try await rig.tracker.stop(app: .googleDocs)
        rig.pass(60)
        let tracker = rig.relaunched()
        try await tracker.start(app: .googleDocs, mode: .alone)
        rig.pass(60)
        try await tracker.stop(app: .googleDocs)
        let session = try await rig.only()
        #expect(session.end == nine + 420 && session.endConfirmed)
    }

    @Test(arguments: [-3_600.0, -120, 120, 3_600])
    func aClockThatWasSetGivesNoCertainEnd(change: Double) async throws {
        for app in [StudyApp.googleDocs, .paper] {
            let rig = Rig()
            try await rig.tracker.start(app: app, mode: .alone)
            try await rig.watch(minutes: 1)
            rig.clock.advance(by: change)
            try await rig.tracker.stop(app: app)
            let session = try await rig.only()
            #expect(!session.endConfirmed)
            #expect(try #require(session.end) >= session.start)
        }
    }

    /// The clock was set by less than what makes a stop uncertain, but the end would be too late.
    @Test func aConfirmedEndIsUnderTwoHoursOnTheWallToo() async throws {
        for (watched, isConfirmed) in [(7_155.0, true), (7_170, false)] {
            let rig = Rig()
            try await rig.tracker.start(app: .paper, mode: .alone)
            rig.clock.advance(by: 30)
            for _ in 0..<Int(watched / 15) { try await rig.check(after: 15) }
            try await rig.tracker.stop(app: .paper)
            #expect(try await rig.only().endConfirmed == isConfirmed)
        }
    }

    // MARK: Starting again

    @Test func aSecondStartWithoutAStopGoesOn() async throws {
        let rig = Rig()
        let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.watch(minutes: 10)
        let second = try await rig.tracker.start(app: .googleDocs, mode: .overMusic)
        #expect(second.id == first.id && second.end == nil)
        #expect(
            rig.player.calls.suffix(2) == [
                .stop, .start(signature: math.signatureID, mode: .overMusic),
            ])
        let overview = try await rig.tracker.overview(from: nine, to: nine + 3_600)
        #expect(overview.running?.id == first.id && overview.needsEnd.isEmpty)
        try await rig.watch(minutes: 10)
        try await rig.tracker.stop(app: .googleDocs)
        let session = try await rig.only()
        #expect(session.end == nine + 1_200 && session.endConfirmed)
    }

    /// The end that is saved is an hour old by the clock on the wall, but the 2 hours are over.
    @Test func theLimitHoldsAlsoIfTheClockWasSetBack() async throws {
        let rig = Rig()
        let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.watch(minutes: 60)
        rig.clock.advance(by: -3_600)
        try await rig.watch(minutes: 60)
        #expect(rig.player.playing == nil)
        let next = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        #expect(next.id != first.id)
    }

    // MARK: Stores that refuse

    @Test func aStartThatFailsAnywhereLeavesNothingBehind() async throws {
        // Another session runs, one is open from before, and then a new one or a continued one.
        for continues in [false, true] {
            var number = 1
            while true {
                let rig = Rig([
                    StudySession(
                        id: UUID(), app: .quizlet, subjectID: nil, subjectConfirmed: false,
                        mode: .alone, start: nine - 9_000, end: nil)
                ])
                await rig.refusal.refuse(nil)
                try await rig.tracker.start(app: .googleDocs, mode: .alone)
                try await rig.watch(minutes: 5)
                if continues { try await rig.tracker.stop(app: nil) }
                // One more is open, as if an earlier end had been missed.
                _ = try await rig.sessions.begin(
                    app: .paper, mode: .alone, at: nine - Double(number))
                await rig.refusal.refuse(number)
                let app = continues ? StudyApp.googleDocs : .quizlet
                do {
                    try await rig.tracker.start(app: app, mode: .alone)
                    let calls = await rig.refusal.calls
                    if calls.count >= number {
                        // Only the old weeks were refused, and then read one by one.
                        #expect(calls[number - 1] == "12 weeks")
                        #expect(rig.player.playing != nil)
                        number += 1
                        continue
                    }
                    let last = continues ? "finish" : "assign"
                    #expect(calls.last == last)
                    break
                } catch is Refused {}

                let call = await rig.refusal.calls.last ?? ""
                #expect(rig.player.playing == nil, "\(number) \(call)")
                await rig.refusal.refuse(nil)
                try await rig.tracker.check()
                // Only what the start had not even read may still be open.
                let open = try await rig.today().filter { $0.end == nil }
                #expect(open.isEmpty, "\(number) \(call)")
                if continues {
                    let docs = try await rig.only()
                    #expect(docs.end == nine + 300 && docs.endConfirmed, "\(number) \(call)")
                }
                try await rig.tracker.settle()
                let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
                #expect(all.allSatisfy { $0.end != nil }, "\(number) \(call)")
                try await rig.tracker.start(app: app, mode: .alone)
                #expect(rig.player.playing != nil, "\(number) \(call)")
                number += 1
            }
            #expect(number > 4)
        }
    }

    /// It has no subject yet, and goes on after a relaunch.
    @Test func aContinuedSessionGetsAGuessAndKeepsItsEndIfThatFails() async throws {
        let last = StudySession(
            id: UUID(), app: .quizlet, subjectID: nil, subjectConfirmed: false, mode: .alone,
            start: nine - 600, end: nine - 60, endConfirmed: true)
        let rig = Rig([last])
        await rig.refusal.refuse(4)
        await #expect(throws: Refused.self) {
            try await rig.tracker.start(app: .quizlet, mode: .alone)
        }
        #expect(await rig.refusal.calls == ["sessions", "12 weeks", "subjects", "assign"])
        await rig.refusal.refuse(nil)
        try await rig.tracker.check()
        func stored() async throws -> StudySession? {
            try await rig.sessions.sessions(from: nine - 600, to: nine).first
        }
        #expect(try await stored()?.end == nine - 60)
        #expect(try await stored()?.endConfirmed == true)
        let again = try await rig.tracker.start(app: .quizlet, mode: .alone)
        #expect(again.id == last.id && again.subjectID == math.id)
        #expect(rig.player.playing == math.signatureID)
        #expect(try await stored()?.subjectID == math.id)
    }

    @Test func anEndThatWasRefusedKeepsItsTime() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.watch(minutes: 10)
        for _ in 0..<2 {
            await rig.refusal.refuse(1)
            await #expect(throws: Refused.self) { try await rig.tracker.stop(app: nil) }
            rig.pass(600)
        }
        await rig.refusal.refuse(nil)
        try await rig.tracker.settle()
        let session = try await rig.only()
        #expect(session.end == nine + 600 && session.endConfirmed)
    }

    @Test func aSessionThatWasDeletedHoldsUpNothing() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.sessions.deleteAll()
        try await rig.tracker.settle()
        #expect(rig.player.playing == nil)
        try await rig.tracker.start(app: .quizlet, mode: .alone)
        #expect(try await rig.today().map(\.app) == [.quizlet])
    }

    @Test func settlingTriesEveryOpenSession() async throws {
        // Three to end: the running one and two from before. Call 1 reads the last hours.
        // Call 2 reads the weeks before, and settling goes on without an error if it fails.
        for refused in [1, 3, 4, 5] {
            let rig = Rig()
            try await rig.tracker.start(app: .googleDocs, mode: .alone)
            for minutes in [10.0, 20] {
                _ = try await rig.sessions.begin(
                    app: .paper, mode: .alone, at: nine - minutes * 60)
            }
            await rig.refusal.refuse(refused)
            await #expect(throws: Refused.self) { try await rig.tracker.settle() }
            let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
            let open = all.filter { $0.end == nil }.count
            #expect(open == (refused == 1 ? 2 : 1), "\(refused)")
            #expect(rig.player.playing == nil)
        }
    }

    /// Also if the session is from before this start of the app, or settling fails.
    @Test func settlingEndsAllContinuing() async throws {
        for refused in [nil, 1, 3] {
            let rig = Rig()
            let old = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            let tracker = rig.relaunched()
            rig.pass(30)
            await rig.refusal.refuse(refused)
            if refused == nil {
                try await tracker.settle()
            } else {
                await #expect(throws: Refused.self) { try await tracker.settle() }
            }
            await rig.refusal.refuse(nil)
            rig.pass(30)
            // It ended at its start, a minute ago.
            let new = try await tracker.start(app: .googleDocs, mode: .alone)
            #expect(new.id != old.id, "\(String(describing: refused))")
            #expect(try await rig.today().first?.end == nine)
        }
    }

    /// An answer before the start, given while the store couldn't say so, is no end.
    @Test func settlingEndsASessionWithAnImpossibleAnswer() async throws {
        let rig = Rig()
        let old = try await rig.sessions.begin(app: .googleDocs, mode: .alone, at: nine)
        rig.pass(600)
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) {
            try await rig.tracker.confirmEnd(of: old.id, at: nine - 1)
        }
        await rig.refusal.refuse(nil)
        let before = try await rig.tracker.overview(from: nine, to: nine + 3_600)
        #expect(before.needsEnd.map(\.id) == [old.id])
        try await rig.tracker.settle()
        let stored = try await rig.only()
        #expect(stored.end == nine && !stored.endConfirmed)
    }

    // MARK: Stopping after a relaunch

    /// The session whose answer waits for room has its end, so the stop is for the one before it.
    @Test func aStopPassesOverASessionThatHasItsAnswer() async throws {
        let rig = Rig()
        let paper = try await rig.sessions.begin(app: .paper, mode: .alone, at: nine)
        let notes = try await rig.sessions.begin(app: .goodNotes, mode: .alone, at: nine + 60)
        rig.pass(600)
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) {
            try await rig.tracker.confirmEnd(of: notes.id, at: nine + 300)
        }
        // Calls 1 and 2 read the sessions, call 3 saves the answer.
        await rig.refusal.refuse(3)
        await #expect(throws: Refused.self) { try await rig.tracker.stop(app: nil) }
        await rig.refusal.refuse(nil)
        rig.pass(600)
        try await rig.tracker.check()
        let ends = try await rig.today()
        #expect(ends.map(\.id) == [paper.id, notes.id])
        #expect(ends.map(\.end) == [nine + 600, nine + 300])
        #expect(ends.allSatisfy { $0.endConfirmed })
    }

    /// If the sessions can't be read, a waiting answer is saved all the same.
    @Test func aStopThatCannotReadStillSavesWhatWaits() async throws {
        let rig = Rig()
        let notes = try await rig.sessions.begin(app: .goodNotes, mode: .alone, at: nine)
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) {
            try await rig.tracker.confirmEnd(of: notes.id, at: nine + 300)
        }
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) { try await rig.tracker.stop(app: nil) }
        #expect(try await rig.only().end == nine + 300)
    }

    // MARK: Answers

    @Test func anAnsweredSessionIsNotContinued() async throws {
        for isRunning in [true, false] {
            let rig = Rig()
            let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.watch(minutes: 10)
            if !isRunning { try await rig.tracker.stop(app: nil) }
            try await rig.tracker.confirmEnd(of: first.id, at: rig.clock.now)
            rig.pass(30)
            let next = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(next.id != first.id)
            let stored = try await rig.today().first { $0.id == first.id }
            #expect(stored?.end == nine + 600 && stored?.endConfirmed == true)
        }
    }

    @Test func anImpossibleEndChangesNothing() async throws {
        let notANumber = Date(timeIntervalSinceReferenceDate: .nan)
        for time in [nine - 1, notANumber] {
            // Running, ended, and ended while the store refuses.
            for state in 0..<3 {
                let rig = Rig()
                let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
                try await rig.watch(minutes: 10)
                if state == 1 { try await rig.tracker.stop(app: nil) }
                if state == 2 {
                    await rig.refusal.refuse(1)
                    try? await rig.tracker.stop(app: nil)
                    await rig.refusal.refuse(1)
                }
                await #expect(throws: StoreError.endBeforeStart, "\(state)") {
                    try await rig.tracker.confirmEnd(of: session.id, at: time)
                }
                #expect((rig.player.playing != nil) == (state == 0))
                await rig.refusal.refuse(nil)
                await #expect(throws: StoreError.notFound) {
                    try await rig.tracker.confirmEnd(of: UUID(), at: nine)
                }
                if state == 0 { try await rig.tracker.stop(app: nil) }
                try await rig.tracker.check()
                let stored = try await rig.only()
                #expect(stored.end == nine + 600 && stored.endConfirmed, "\(state)")
            }
        }
    }

    /// The store can't say whether it is possible, so it is tried later, and must not get stuck.
    @Test func anAnswerThatTurnsOutImpossibleHoldsUpNothing() async throws {
        let rig = Rig()
        let old = try await rig.sessions.begin(app: .paper, mode: .alone, at: nine)
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) {
            try await rig.tracker.confirmEnd(of: old.id, at: nine - 1)
        }
        await rig.refusal.refuse(nil)
        try await rig.tracker.check()
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        #expect(rig.player.playing != nil)
    }

    private static let other = Subject(
        id: UUID(), name: "Other", signatureID: SignatureID(rawValue: "sig-b"), studyApps: [],
        schedule: [])

    /// A question answered in bed must not start a sound, whatever is answered.
    @Test func noChoiceBringsBackASoundThatIsOver() async throws {
        for state in ["lost", "just silent", "over", "silent and over", "answered", "settled"] {
            for chosen in [math, Self.other] {
                let rig = Rig()
                try await rig.subjects.save(Self.other)
                if state == "silent and over" { rig.player.failNext(with: Refused()) }
                let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
                try await rig.watch(minutes: 5)
                switch state {
                case "lost":
                    rig.player.stopByItself()
                    try await rig.watch(minutes: 1)
                case "just silent": rig.player.switchHeadphones()
                case "answered": try await rig.tracker.confirmEnd(of: session.id, at: nine + 60)
                case "settled": try await rig.tracker.settle()
                default: rig.pass(7_200 - 300)
                }
                try await rig.tracker.confirm(subject: chosen.id, for: session.id)
                // The old loop may come back in other headphones, but only for its own subject.
                rig.player.resumeInOtherHeadphones()
                let mayPlay = state == "just silent" && chosen.id == math.id
                #expect((rig.player.playing != nil) == mayPlay, "\(state) \(chosen.name)")
                let stored = try await rig.only()
                #expect(stored.subjectID == chosen.id && stored.subjectConfirmed)
            }
        }
    }

    /// No headphones at the start, so the choice is the second chance, in the mode of this start.
    @Test func aSilentSessionGetsItsSoundAndACertainEnd() async throws {
        let rig = Rig()
        rig.player.failNext(with: Refused())
        let session = try await rig.tracker.start(app: .googleDocs, mode: .overMusic)
        try await rig.watch(minutes: 2)
        rig.player.failNext(with: Refused())
        try await rig.tracker.confirm(subject: math.id, for: session.id)
        #expect(rig.player.playing == nil)
        let overview = try await rig.tracker.overview(from: nine, to: nine + 3_600)
        #expect(overview.running?.id == session.id)
        try await rig.tracker.confirm(subject: math.id, for: session.id)
        #expect(rig.player.calls.last == .start(signature: math.signatureID, mode: .overMusic))
        try await rig.watch(minutes: 5)
        try await rig.tracker.stop(app: .googleDocs)
        let stored = try await rig.only()
        #expect(stored.end == nine + 420 && stored.endConfirmed)
    }

    /// The 10 minutes count from the last start, and the clock on the wall has no say.
    @Test func theFirstSoundIsTimedFromTheLastStart() async throws {
        for (minutes, plays) in [(9, true), (10, false)] {
            let rig = Rig()
            rig.player.failNext(with: Refused())
            let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.watch(minutes: 30)
            rig.player.failNext(with: Refused())
            let again = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(again.id == first.id)
            try await rig.watch(minutes: minutes)
            rig.clock.advance(by: plays ? 3_600 : -3_600)
            try await rig.tracker.confirm(subject: math.id, for: first.id)
            #expect((rig.player.playing != nil) == plays, "\(minutes)")
            #expect(try await rig.only().subjectConfirmed)
        }
    }

    @Test func aChoiceThatCannotBeSavedChangesNothing() async throws {
        for refused in 1...2 {
            let rig = Rig()
            try await rig.subjects.save(Self.other)
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            let calls = rig.player.calls
            await rig.refusal.refuse(refused)
            await #expect(throws: Refused.self) {
                try await rig.tracker.confirm(subject: Self.other.id, for: session.id)
            }
            #expect(rig.player.calls == calls)
            #expect(try await rig.only().subjectID == math.id)
        }
    }

    /// Each app has its own subject, which may change in the course of the day.
    @Test func severalSubjectsInOneDay() async throws {
        let rig = Rig()
        try await rig.subjects.save(Self.other)
        let (first, second) = (math.id, Self.other.id)
        // Which app, the subject guessed, and the one that is chosen, if any.
        let day: [(app: StudyApp, guess: SubjectID, chosen: SubjectID?)] = [
            (.googleDocs, first, nil), (.quizlet, first, second), (.googleDocs, first, nil),
            (.quizlet, second, nil), (.goodNotes, first, second), (.googleDocs, first, second),
            (.googleDocs, second, first), (.quizlet, second, nil),
        ]
        for (number, part) in day.enumerated() {
            let session = try await rig.tracker.start(app: part.app, mode: .alone)
            #expect(session.subjectID == part.guess, "\(number)")
            try await rig.watch(minutes: 1)
            if let chosen = part.chosen {
                try await rig.tracker.confirm(subject: chosen, for: session.id)
            }
            let now = part.chosen ?? part.guess
            let sound = now == first ? math.signatureID : Self.other.signatureID
            #expect(rig.player.playing == sound, "\(number)")
            try await rig.watch(minutes: 9)
            try await rig.tracker.stop(app: part.app)
            rig.pass(600)
        }
        let overview = try await rig.tracker.overview(from: nine, to: rig.clock.now)
        #expect(overview.usable.map(\.subjectID) == day.map { $0.chosen ?? $0.guess })
        #expect(overview.usable.map(\.subjectConfirmed) == day.map { $0.chosen != nil })
        #expect(overview.needsEnd.isEmpty && overview.running == nil)
    }

    /// It waits, as the store couldn't say that it is no answer.
    @Test func anAnswerThatIsNotANumberIsNoEnd() async throws {
        let rig = Rig()
        let old = try await rig.sessions.begin(app: .googleDocs, mode: .alone, at: nine)
        rig.pass(600)
        await rig.refusal.refuse(1)
        await #expect(throws: Refused.self) {
            try await rig.tracker.confirmEnd(
                of: old.id, at: Date(timeIntervalSinceReferenceDate: .nan))
        }
        await rig.refusal.refuse(nil)
        let before = try await rig.tracker.overview(from: nine, to: nine + 3_600)
        #expect(before.needsEnd == [old])
        try await rig.tracker.settle()
        let stored = try await rig.only()
        #expect(stored.end == nine && !stored.endConfirmed)
    }

    // MARK: Reading

    /// Every read fetches the whole table, so steps are only for a store with damage in it.
    @Test func withoutDamageNothingIsReadInSteps() async throws {
        let rig = Rig()
        await rig.refusal.refuse(nil)
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        #expect(
            await rig.refusal.calls == ["sessions", "12 weeks", "subjects", "begin", "assign"])
        await rig.refusal.refuse(nil)
        _ = try await rig.tracker.overview(from: nine, to: nine + 60)
        #expect(await rig.refusal.calls == ["sessions", "12 weeks"])
        await rig.refusal.refuse(nil)
        try await rig.tracker.settle()
        #expect(await rig.refusal.calls == ["sessions", "12 weeks", "finish"])
        await rig.refusal.refuse(nil)
        try await rig.tracker.stop(app: nil)
        #expect(await rig.refusal.calls == ["sessions", "12 weeks"])
    }

    /// Sessions at the very edges of the steps, each found once.
    @Test func nothingIsReadTwiceOrLeftOutAtAnEdge() async throws {
        let (hour, week) = (3_600.0, 7 * 86_400.0)
        func open(_ start: Date) -> StudySession {
            StudySession(
                id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone,
                start: start, end: nil)
        }
        // The strict part begins 3 hours ago. The last step begins 12 weeks before that.
        let edges = [0, 3 * hour, week, 11 * week, 12 * week].map { nine - 3 * hour - $0 }
        let found = (edges + edges.dropLast().map { $0 - 1 }).map(open)
        let tooOld = open(edges[4] - 1)
        for inSteps in [false, true] {
            let rig = Rig(found + [tooOld])
            await rig.refusal.refuse(inSteps ? 2 : nil)
            let before = try await rig.tracker.overview(from: nine - 3 * hour, to: nine)
            #expect(await rig.refusal.calls.count == (inSteps ? 15 : 2))
            #expect(before.needsEnd.map(\.start) == found.map(\.start).sorted())
            await rig.refusal.refuse(inSteps ? 2 : nil)
            try await rig.tracker.settle()
            let ends = await rig.refusal.calls.filter { $0 == "finish" }
            #expect(ends.count == found.count, "\(inSteps)")
            let left = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
            #expect(left.filter { $0.end == nil } == [tooOld])
        }
    }

    /// Not even the hours before the range can be read, but the tracker knows what it is playing.
    @Test func theRunningSessionIsShownWithoutTheStore() async throws {
        for hasSound in [true, false] {
            let rig = Rig()
            if !hasSound { rig.player.failNext(with: Refused()) }
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect((rig.player.playing != nil) == hasSound)
            try await rig.watch(minutes: 20)
            for refused: Set<Int> in [[], [2, 3]] {
                await rig.refusal.refuse(all: refused)
                let day = try await rig.tracker.overview(from: nine + 600, to: nine + 86_400)
                #expect(day.running == session, "\(hasSound) \(refused)")
                #expect(day.needsEnd.isEmpty && day.usable.isEmpty)
                // It isn't in a range that ends before it.
                await rig.refusal.refuse(all: refused)
                let before = try await rig.tracker.overview(from: nine - 60, to: nine)
                #expect(before.running == nil && before.needsEnd.isEmpty)
            }
        }
    }

    /// Call 2 reads the 12 weeks, 3 the hours before the strict part, 4 the rest of that week, and 5
    /// the week before. The last choice was made 25 hours ago.
    @Test func aGuessNeedsAllThatCameAfterIt() async throws {
        for (refused, hasGuess) in [(3, false), (4, false), (5, true), (15, true)] {
            for hasClass in [false, true] {
                let rig = Rig()
                if hasClass {
                    var inClass = Self.other
                    inClass.schedule = (1...7).map {
                        WeeklySlot(weekday: $0, startMinute: 0, endMinute: 24 * 60)
                    }
                    try await rig.subjects.save(inClass)
                }
                await rig.refusal.refuse(all: [2, refused])
                let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
                let expected = hasClass ? Self.other.id : hasGuess ? math.id : nil
                #expect(session.subjectID == expected, "\(refused) \(hasClass)")
                #expect((rig.player.playing != nil) == (expected != nil))
            }
        }
    }

    // MARK: Order

    /// An intent that iOS gives up on must not leave its work half done.
    @Test func aCancelledCallerChangesNothingInTheOrder() async throws {
        let rig = Rig()
        for _ in 0..<50 {
            let start = Task { try await rig.tracker.start(app: .googleDocs, mode: .alone) }
            start.cancel()
            _ = try await start.value
            #expect(rig.player.playing != nil)
            let stop = Task { try await rig.tracker.stop(app: nil) }
            stop.cancel()
            try await stop.value
            #expect(rig.player.playing == nil)
        }
    }

    @Test func manyCallsAtOnceEndInOrder() async throws {
        let rig = Rig()
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<200 {
                group.addTask {
                    let app = StudyApp.allCases[number % 3]
                    switch number % 4 {
                    case 0, 1: _ = try? await rig.tracker.start(app: app, mode: .alone)
                    case 2: try? await rig.tracker.stop(app: nil)
                    default: try? await rig.tracker.check()
                    }
                }
            }
        }
        // Whatever the order was, at most the last one is open, and it plays if and only if a
        // session is running. A continued one still has its old end in the store.
        let open = try await rig.today().filter { $0.end == nil }
        let running = try await rig.tracker.overview(from: nine, to: nine + 1).running
        #expect(open.isEmpty || open.map(\.id) == [running?.id])
        #expect((rig.player.playing != nil) == (running != nil))
        try await rig.tracker.settle()
        #expect(rig.player.playing == nil)
        #expect(try await rig.today().allSatisfy { $0.end != nil })
    }

    @Test func aStopWithNothingOpenStillStopsTheSound() async throws {
        let rig = Rig()
        try await rig.tracker.stop(app: .googleDocs)
        #expect(rig.player.calls == [.stop])
        #expect(try await rig.today().isEmpty)
    }

    @Test func aStopForAnotherAppAfterARelaunchChangesNothing() async throws {
        let rig = Rig()
        try await rig.tracker.start(app: .goodNotes, mode: .alone)
        let tracker = rig.relaunched()
        try await tracker.stop(app: .googleDocs)
        #expect(try await rig.only().end == nil)
    }

    @Test func checksComeOftenEnough() {
        #expect(SessionTracker.checkInterval == .seconds(15))
    }
}
