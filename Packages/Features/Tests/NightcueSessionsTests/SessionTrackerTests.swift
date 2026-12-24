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

/// Stores that count their calls together, and refuse one of them.
private actor Refusal {
    private(set) var calls: [String] = []
    private var refused: Int?

    func refuse(_ number: Int?) {
        calls = []
        refused = number
    }
    func pass(_ call: String) throws {
        calls.append(call)
        if calls.count == refused { throw Refused() }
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
        try await refusal.pass("sessions")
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
                    #expect(calls.count < number)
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
        // The sessions, the subjects, the end that is no longer confirmed, and then the guess.
        await rig.refusal.refuse(4)
        await #expect(throws: Refused.self) {
            try await rig.tracker.start(app: .quizlet, mode: .alone)
        }
        #expect(await rig.refusal.calls == ["sessions", "subjects", "finish", "assign"])
        await rig.refusal.refuse(nil)
        try await rig.tracker.check()
        func stored() async throws -> StudySession? {
            try await rig.sessions.sessions(from: nine - 600, to: nine).first
        }
        #expect(try await stored()?.end == nine - 60)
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
        // Whatever the order was, at most the last one is open, and only that one has a sound.
        let open = try await rig.today().filter { $0.end == nil }
        #expect(open.count <= 1)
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
