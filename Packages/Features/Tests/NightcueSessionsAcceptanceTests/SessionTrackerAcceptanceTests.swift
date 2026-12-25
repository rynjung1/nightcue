import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let minute = 60.0
private let hour = 3_600.0
private struct Refused: Error {}

/// Refuses to save the first ends, as with full storage, and to read any range with a damaged
/// session in it. All else goes on to the store.
private actor FaultyStore: StudySessionStore {
    private let store: FakeStudySessionStore
    private var refusals: Int
    private let damaged: Date?

    init(_ store: FakeStudySessionStore, refusals: Int, damaged: Date?) {
        self.store = store
        self.refusals = refusals
        self.damaged = damaged
    }
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await store.begin(app: app, mode: mode, at: time)
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        if refusals > 0 {
            refusals -= 1
            throw Refused()
        }
        try await store.finish(id, at: time, confirmed: confirmed)
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await store.assign(subject: subject, to: session, confirmed: confirmed)
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        if let damaged, damaged >= from, damaged < to { throw Refused() }
        return try await store.sessions(from: from, to: to)
    }
    func deleteAll() async throws { try await store.deleteAll() }
}

/// A tracker with fakes, a wall clock that can be set, and a time since the start that can't.
private final class Rig: Sendable {
    let nine = Date(timeIntervalSince1970: 1_700_000_000)
    let math = Subject(
        id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
        schedule: [])
    let subjects: FakeSubjectStore
    let sessions: FakeStudySessionStore
    let player = FakeStudySoundPlayer()
    let clock: FakeClock
    let real: FakeClock
    let tracker: SessionTracker

    /// With `knowsSubject`, an older session of each app makes the guess.
    init(
        knowsSubject: Bool = true, open: [StudySession] = [],
        player other: (any StudySoundPlayer)? = nil,
        refusedEnds: Int = 0, damaged: Date? = nil
    ) {
        let (nine, math) = (nine, math)
        let old = StudyApp.allCases.map {
            StudySession(
                id: UUID(), app: $0, subjectID: math.id, subjectConfirmed: true, mode: .alone,
                start: nine - 48 * hour, end: nine - 47 * hour, endConfirmed: true)
        }
        subjects = FakeSubjectStore(subjects: knowsSubject ? [math] : [])
        sessions = FakeStudySessionStore(sessions: (knowsSubject ? old : []) + open)
        clock = FakeClock(now: nine)
        let real = FakeClock(now: nine)
        self.real = real
        let zero = ContinuousClock.now
        tracker = SessionTracker(
            subjects: subjects,
            sessions: FaultyStore(sessions, refusals: refusedEnds, damaged: damaged),
            player: other ?? player, clock: clock,
            uptime: { zero.advanced(by: .seconds(real.now.timeIntervalSince(nine))) },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    func pass(_ seconds: Double) {
        clock.advance(by: seconds)
        real.advance(by: seconds)
    }

    /// Lets time pass as the app would see it, with a check every 15 s.
    func run(_ seconds: Double) async throws {
        var left = seconds
        while left > 0 {
            pass(min(15, left))
            left -= 15
            try await tracker.check()
        }
    }

    /// The sessions since nine o'clock, oldest first.
    func all() async throws -> [StudySession] {
        try await sessions.sessions(from: nine, to: .distantFuture)
    }

    func openSession(_ app: StudyApp, minutesAgo: Double) -> StudySession {
        Self.openSession(app, start: nine - minutesAgo * minute)
    }
    static func openSession(_ app: StudyApp, start: Date) -> StudySession {
        StudySession(
            id: UUID(), app: app, subjectID: nil, subjectConfirmed: false, mode: .alone,
            start: start, end: nil, endConfirmed: false)
    }
}

/// A player whose `start` waits until it is let go, as it may while headphones connect.
private actor SlowPlayer: StudySoundPlayer {
    private var playing = false
    private var entered = false
    private var released = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    var isPlaying: Bool { playing }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        entered = true
        enteredWaiter?.resume()
        enteredWaiter = nil
        if !released { await withCheckedContinuation { releaseWaiter = $0 } }
        playing = true
    }
    func stop() async { playing = false }
    func waitUntilEntered() async {
        if !entered { await withCheckedContinuation { enteredWaiter = $0 } }
    }
    func release() {
        released = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

@Suite struct SessionTrackerStartAcceptanceTests {
    @Test func startPlaysTheGuessedSubjectAndRecordsIt() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .overMusic)
        #expect(rig.player.playing == rig.math.signatureID)
        #expect(
            rig.player.calls.last == .start(signature: rig.math.signatureID, mode: .overMusic))
        let stored = try await rig.all()
        #expect(stored == [session])
        #expect(session.subjectID == rig.math.id && !session.subjectConfirmed)
        #expect(session.start == rig.nine && session.end == nil)
    }

    /// Without headphones, or without a subject to play, the minutes still count for something.
    @Test func withoutSoundTheSessionIsStillRecorded() async throws {
        for knowsSubject in [true, false] {
            let rig = Rig(knowsSubject: knowsSubject)
            if knowsSubject { rig.player.failNext(with: Refused()) }
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(rig.player.playing == nil)
            #expect(try await rig.all().map(\.id) == [session.id])
            let overview = try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
            #expect(overview.running?.id == session.id)
        }
    }

    @Test func openingItAgainWithinTwoMinutesContinuesTheSession() async throws {
        let rig = Rig()
        let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(30 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        rig.pass(2 * minute)
        let again = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        #expect(again.id == first.id)
        #expect(rig.player.playing == rig.math.signatureID)
        // If the app ended now, the old end may not pass for the real one.
        #expect(try await rig.all().map(\.endConfirmed) == [false])
        try await rig.run(10 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        let stored = try await rig.all()
        #expect(stored.map(\.end) == [rig.nine + 42 * minute])
        #expect(stored.map(\.endConfirmed) == [true])
    }

    @Test func anotherAppEndsTheSessionBefore() async throws {
        let rig = Rig()
        let docs = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        let cards = try await rig.tracker.start(app: .quizlet, mode: .alone)
        let stored = try await rig.all()
        #expect(stored.map(\.id) == [docs.id, cards.id])
        #expect(stored.first?.end == rig.nine + 10 * minute)
        #expect(stored.first?.endConfirmed == false)
        #expect(stored.last?.end == nil)
        #expect(rig.player.playing == rig.math.signatureID)
    }

    /// iOS may tell that Docs closed only after Quizlet has opened.
    @Test func aLateCloseOfAnotherAppChangesNothing() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        let cards = try await rig.tracker.start(app: .quizlet, mode: .alone)
        try await rig.tracker.stop(app: .googleDocs)
        #expect(rig.player.playing == rig.math.signatureID)
        #expect(try await rig.all().last?.end == nil)
        try await rig.run(minute)
        try await rig.tracker.stop(app: nil)
        #expect(rig.player.playing == nil)
        let last = try await rig.all().last
        #expect(last?.id == cards.id && last?.end == rig.nine + 11 * minute)
    }

    /// Calls are handled one after the other, in the order they come.
    @Test(.timeLimit(.minutes(5)))
    func aStopWhileTheStartStillWaitsLeavesNothingPlaying() async throws {
        let slow = SlowPlayer()
        let rig = Rig(player: slow)
        let start = Task { try await rig.tracker.start(app: .googleDocs, mode: .alone) }
        await slow.waitUntilEntered()
        let stop = Task { try await rig.tracker.stop(app: .googleDocs) }
        try await Task.sleep(for: .milliseconds(100))
        await slow.release()
        _ = try await start.value
        try await stop.value
        #expect(await !slow.isPlaying)
        let stored = try await rig.all()
        #expect(stored.count == 1 && stored.allSatisfy { $0.end != nil })
    }

    @Test func aStoreThatRefusesLeavesNothingPlaying() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(minute)
        rig.sessions.failNext(with: Refused())
        await #expect(throws: (any Error).self) {
            try await rig.tracker.start(app: .quizlet, mode: .alone)
        }
        #expect(rig.player.playing == nil)
    }
}

@Suite struct SessionTrackerEndAcceptanceTests {
    @Test func aStopThatWasSeenIsConfirmed() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(30 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        #expect(rig.player.playing == nil)
        let stored = try await rig.all()
        #expect(stored.map(\.end) == [rig.nine + 30 * minute])
        #expect(stored.map(\.endConfirmed) == [true])
    }

    /// Nobody may sleep beside a forgotten loop, whatever the clock on the wall says.
    @Test func everySessionEndsAfterTwoHours() async throws {
        for app in [StudyApp.googleDocs, .goodNotes, .paper] {
            for change in [0, -hour, hour] {
                let rig = Rig()
                let first = try await rig.tracker.start(app: app, mode: .alone)
                try await rig.run(hour)
                rig.clock.advance(by: change)
                try await rig.run(hour - 15)
                #expect(rig.player.playing != nil, "\(app) \(change)")
                try await rig.run(15)
                #expect(rig.player.playing == nil, "\(app) \(change)")
                let stored = try await rig.all().first { $0.id == first.id }
                #expect(stored?.end != nil && stored?.endConfirmed == false, "\(app) \(change)")
                if change == 0 { #expect(stored?.end == rig.nine + 2 * hour) }
                let next = try await rig.tracker.start(app: app, mode: .alone)
                #expect(next.id != first.id, "\(app) \(change)")
            }
        }
    }

    /// A stop that comes when the two hours are over is no better than the limit.
    @Test func aStopAfterTwoHoursIsNotConfirmed() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .paper, mode: .alone)
        try await rig.run(2 * hour - 15)
        rig.pass(15)
        try await rig.tracker.stop(app: nil)
        let stored = try await rig.all()
        #expect(stored.map(\.endConfirmed) == [false])
        #expect(try #require(stored.first?.end) <= rig.nine + 2 * hour)
    }

    /// A continued session keeps its two hours, which count from its first start.
    @Test func continuingDoesNotGiveTwoMoreHours() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(hour)
        try await rig.tracker.stop(app: .googleDocs)
        rig.pass(minute)
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(59 * minute)
        #expect(rig.player.playing == nil)
        #expect(try await rig.all().count == 1)
    }

    /// Earbuds out, then a lock that nobody saw, then the stop.
    @Test func aLoopThatStoppedUnseenLeavesTheEndOpen() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        rig.player.stopByItself()
        let overview = try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
        #expect(overview.running == nil && overview.needsEnd.map(\.id) == [session.id])
        try await rig.run(20 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        let stored = try await rig.all()
        #expect(stored.map(\.end) == [rig.nine + 10 * minute])
        #expect(stored.map(\.endConfirmed) == [false])
    }

    /// The loop is silent for up to 2 s when the output moves to other headphones.
    @Test func otherHeadphonesDoNotEndTheSession() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        rig.player.switchHeadphones()
        rig.pass(1)
        try await rig.tracker.check()
        rig.player.resumeInOtherHeadphones()
        try await rig.run(10 * minute)
        #expect(rig.player.playing != nil)
        try await rig.tracker.stop(app: .googleDocs)
        let stored = try await rig.all()
        #expect(stored.map(\.end) == [rig.nine + 20 * minute + 1])
        #expect(stored.map(\.endConfirmed) == [true])
    }

    /// iOS suspended the app: a lock in that time was missed, also if the loop plays again.
    @Test func timeWithoutChecksLeavesTheEndOpen() async throws {
        for checksAfter in [false, true] {
            let rig = Rig()
            _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(10 * minute)
            rig.pass(20 * minute)
            if checksAfter { try await rig.run(5 * minute) }
            try await rig.tracker.stop(app: .googleDocs)
            let stored = try await rig.all()
            #expect(stored.map(\.end) == [rig.nine + 10 * minute])
            #expect(stored.map(\.endConfirmed) == [false])
        }
    }

    /// Without sound nothing keeps the app running, so a lock may have been missed.
    @Test func aSilentSessionInAnAppIsNotConfirmed() async throws {
        let rig = Rig(knowsSubject: false)
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        rig.pass(30 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        #expect(try await rig.all().map(\.endConfirmed) == [false])
    }

    /// Paper and the iPad go on beside a locked phone, so the stop itself is the end. That holds
    /// also when iOS had ended the app in between.
    @Test func awayFromThePhoneAStopIsConfirmed() async throws {
        for (app, confirmed) in [
            (StudyApp.paper, true), (.goodNotes, true), (.googleDocs, false), (.quizlet, false),
        ] {
            let silent = Rig(knowsSubject: false)
            _ = try await silent.tracker.start(app: app, mode: .alone)
            silent.pass(30 * minute)
            try await silent.tracker.stop(app: app)
            #expect(try await silent.all().map(\.endConfirmed) == [confirmed], "\(app)")

            let nine = Date(timeIntervalSince1970: 1_700_000_000)
            for (minutesAgo, young) in [(40.0, true), (120.0, false)] {
                let open = Rig.openSession(app, start: nine - minutesAgo * minute)
                let relaunched = Rig(open: [open])
                try await relaunched.tracker.stop(app: app)
                let stored = try await relaunched.sessions.sessions(
                    from: .distantPast, to: .distantFuture
                ).first { $0.id == open.id }
                #expect(stored?.end != nil, "\(app) \(minutesAgo)")
                #expect(stored?.endConfirmed == (confirmed && young), "\(app) \(minutesAgo)")
                if confirmed && young { #expect(stored?.end == nine) }
                if !confirmed { #expect(stored?.end == open.start) }
            }
        }
    }
}

@Suite struct SessionTrackerSettleAcceptanceTests {
    /// Start Night: the loop is off and no session stays open, whatever was open before.
    @Test func settlingStopsTheLoopAndLeavesNoSessionOpen() async throws {
        let nine = Date(timeIntervalSince1970: 1_700_000_000)
        let left = Rig.openSession(.quizlet, start: nine - 30 * hour)
        // It starts later than the one that is playing, as after a clock that was set back.
        let paper = Rig.openSession(.paper, start: nine + 5 * minute)
        let rig = Rig(open: [left, paper])
        let started = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        try await rig.tracker.settle()
        #expect(rig.player.playing == nil)
        let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
        #expect(all.allSatisfy { $0.end != nil })
        let ended = all.filter { [left.id, paper.id, started.id].contains($0.id) }
        #expect(ended.count == 3 && ended.allSatisfy { !$0.endConfirmed })
        #expect(ended.first { $0.id == started.id }?.end == rig.nine + 10 * minute)
    }

    @Test func theSoundStopsAlsoIfTheStoreRefuses() async throws {
        for end in ["stop", "settle", "limit"] {
            let rig = Rig()
            _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(2 * hour - 15)
            if end == "limit" { rig.pass(15) }
            rig.sessions.failNext(with: Refused())
            await #expect(throws: (any Error).self, "\(end)") {
                switch end {
                case "stop": try await rig.tracker.stop(app: nil)
                case "settle": try await rig.tracker.settle()
                default: try await rig.tracker.check()
                }
            }
            #expect(rig.player.playing == nil, "\(end)")
            // The next check saves the end that was missed.
            try await rig.tracker.check()
            #expect(try await rig.all().allSatisfy { $0.end != nil }, "\(end)")
            #expect(rig.player.playing == nil, "\(end)")
        }
    }

    /// A loop that waits for other headphones is silent, but only `stop()` ends the wait.
    @Test func noEndLetsAWaitingLoopComeBack() async throws {
        for end in ["stop", "settle", "limit", "other app"] {
            let rig = Rig()
            _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(2 * hour - 15)
            rig.player.switchHeadphones()
            switch end {
            case "stop": try await rig.tracker.stop(app: nil)
            case "settle": try await rig.tracker.settle()
            case "limit":
                rig.pass(15)
                try await rig.tracker.check()
            default:
                try await rig.subjects.deleteAll()  // so that the new session has nothing to play
                _ = try await rig.tracker.start(app: .quizlet, mode: .alone)
            }
            rig.player.resumeInOtherHeadphones()
            #expect(rig.player.playing == nil, "\(end)")
        }
    }

    /// Opening a screen never ends a session.
    @Test func theOverviewChangesNothing() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        let (before, calls) = (try await rig.all(), rig.player.calls)
        rig.pass(3 * hour)
        _ = try await rig.tracker.overview(from: rig.nine, to: rig.nine + 24 * hour)
        #expect(try await rig.all() == before)
        #expect(rig.player.calls == calls)
        #expect(rig.player.playing != nil && before.map(\.id) == [session.id])
    }
}

/// What Ryan answers goes through the tracker, so that nothing it still knows replaces it.
@Suite struct SessionAnswerAcceptanceTests {
    /// The stored session with this id.
    private func stored(_ id: UUID, _ rig: Rig) async throws -> StudySession {
        let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
        return try #require(all.first { $0.id == id })
    }

    @Test func anAnsweredEndStaysWhateverComesNext() async throws {
        for next in ["stop", "start", "settle", "limit"] {
            let rig = Rig()
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(10 * minute)
            rig.player.stopByItself()
            try await rig.run(5 * minute)
            try await rig.tracker.confirmEnd(of: session.id, at: rig.nine + 8 * minute)
            let overview = try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
            #expect(overview.needsEnd.isEmpty && overview.running == nil, "\(next)")
            #expect(overview.usable.map(\.id) == [session.id], "\(next)")
            switch next {
            case "stop": try await rig.tracker.stop(app: .googleDocs)
            case "start": _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            case "settle": try await rig.tracker.settle()
            default: try await rig.run(2 * hour)
            }
            let after = try await stored(session.id, rig)
            #expect(after.end == rig.nine + 8 * minute && after.endConfirmed, "\(next)")
        }
    }

    /// The tracker still holds its own end, as the store refused it.
    @Test func anAnswerReplacesAnEndThatCouldNotBeSaved() async throws {
        let rig = Rig(knowsSubject: false)
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        rig.pass(10 * minute)
        rig.sessions.failNext(with: Refused())
        await #expect(throws: (any Error).self) { try await rig.tracker.stop(app: nil) }
        try await rig.tracker.confirmEnd(of: session.id, at: rig.nine + 8 * minute)
        try await rig.tracker.check()
        let after = try await stored(session.id, rig)
        #expect(after.end == rig.nine + 8 * minute && after.endConfirmed)
    }

    @Test func anAnswerThatCouldNotBeSavedIsSavedLater() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        rig.sessions.failNext(with: Refused())
        await #expect(throws: (any Error).self) {
            try await rig.tracker.confirmEnd(of: session.id, at: rig.nine + 8 * minute)
        }
        #expect(rig.player.playing == nil)
        try await rig.tracker.check()
        let after = try await stored(session.id, rig)
        #expect(after.end == rig.nine + 8 * minute && after.endConfirmed)
    }

    @Test func anAnswerEndsTheRunningSessionAndItsSound() async throws {
        for waits in [false, true] {
            let rig = Rig()
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(10 * minute)
            if waits { rig.player.switchHeadphones() }
            try await rig.tracker.confirmEnd(of: session.id, at: rig.clock.now)
            rig.player.resumeInOtherHeadphones()
            #expect(rig.player.playing == nil)
        }
    }

    @Test func anAnswerAboutAnotherSessionLeavesTheSoundAlone() async throws {
        let rig = Rig()
        let docs = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        let cards = try await rig.tracker.start(app: .quizlet, mode: .alone)
        try await rig.tracker.confirmEnd(of: docs.id, at: rig.nine + 9 * minute)
        #expect(rig.player.playing != nil)
        #expect(try await stored(docs.id, rig).endConfirmed)
        #expect(try await stored(cards.id, rig).end == nil)
    }

    @Test func anEndBeforeTheStartIsRefusedAndChangesNothing() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        await #expect(throws: StoreError.endBeforeStart) {
            try await rig.tracker.confirmEnd(of: session.id, at: rig.nine - 1)
        }
        #expect(rig.player.playing != nil)
        try await rig.run(minute)
        try await rig.tracker.stop(app: .googleDocs)
        let after = try await stored(session.id, rig)
        #expect(after.end == rig.nine + 11 * minute && after.endConfirmed)
    }

    /// No guess was possible, so the session began in silence. A tap within a minute loses nothing.
    @Test func choosingTheSubjectStartsItsSound() async throws {
        for (wait, isCertain) in [(20.0, true), (90.0, false)] {
            let rig = Rig(knowsSubject: false)
            let session = try await rig.tracker.start(app: .googleDocs, mode: .overMusic)
            try await rig.subjects.save(rig.math)
            rig.pass(wait)
            try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
            #expect(
                rig.player.calls.last == .start(signature: rig.math.signatureID, mode: .overMusic))
            #expect(rig.player.playing == rig.math.signatureID)
            try await rig.run(10 * minute)
            try await rig.tracker.stop(app: .googleDocs)
            let after = try await stored(session.id, rig)
            #expect(after.subjectID == rig.math.id && after.subjectConfirmed)
            #expect(after.endConfirmed == isCertain, "\(wait)")
        }
    }

    /// A question answered in bed must not start a sound for a session whose end was missed.
    @Test func aSubjectChosenLateIsOnlySaved() async throws {
        for (wait, plays) in [(10 * minute - 1, true), (10 * minute, false), (hour, false)] {
            let rig = Rig(knowsSubject: false)
            let session = try await rig.tracker.start(app: .goodNotes, mode: .alone)
            try await rig.subjects.save(rig.math)
            rig.pass(wait)
            try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
            #expect((rig.player.playing != nil) == plays, "\(wait)")
            let after = try await stored(session.id, rig)
            #expect(after.subjectID == rig.math.id && after.subjectConfirmed, "\(wait)")
        }
    }

    @Test func anotherSubjectChangesTheSoundAndTheSameOneDoesNot() async throws {
        let rig = Rig()
        let other = Subject(
            id: UUID(), name: "Other", signatureID: SignatureID(rawValue: "sig-b"), studyApps: [],
            schedule: [])
        try await rig.subjects.save(other)
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(minute)
        let before = rig.player.calls
        try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
        #expect(rig.player.calls == before)
        #expect(try await stored(session.id, rig).subjectConfirmed)
        try await rig.tracker.confirm(subject: other.id, for: session.id)
        #expect(rig.player.playing == other.signatureID)
        #expect(try await stored(session.id, rig).subjectID == other.id)
        // If the new sound can't play, the old one doesn't go on under the wrong subject.
        rig.player.failNext(with: Refused())
        try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
        #expect(rig.player.playing == nil)
        #expect(try await stored(session.id, rig).subjectID == rig.math.id)
    }

    /// Sound comes only for a session that is going on, and not again after it was lost.
    @Test func confirmingASubjectBringsNoSoundBack() async throws {
        for state in ["ended", "lost", "over"] {
            let rig = Rig()
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(10 * minute)
            switch state {
            case "ended": try await rig.tracker.stop(app: nil)
            case "lost":
                rig.player.stopByItself()
                try await rig.run(minute)
            default:
                rig.player.stopByItself()
                rig.pass(2 * hour)
            }
            try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
            #expect(rig.player.playing == nil, "\(state)")
            #expect(try await stored(session.id, rig).subjectConfirmed, "\(state)")
        }
    }

    @Test func aSubjectThatIsGoneIsRefused() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        await #expect(throws: StoreError.notFound) {
            try await rig.tracker.confirm(subject: UUID(), for: session.id)
        }
        #expect(rig.player.playing == rig.math.signatureID)
        #expect(try await stored(session.id, rig).subjectID == rig.math.id)
    }
}

/// From the review and the audit of task 5a.
@Suite struct SessionTrackerRepairAcceptanceTests {
    @Test func settlingEndsSessionsFromBeforeThisStart() async throws {
        let nine = Date(timeIntervalSince1970: 1_700_000_000)
        let open = [
            Rig.openSession(.quizlet, start: nine - 30 * hour),
            Rig.openSession(.paper, start: nine - 10 * minute),
        ]
        let rig = Rig(open: open)
        try await rig.tracker.settle()
        let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
        for one in open {
            let after = try #require(all.first { $0.id == one.id })
            #expect(after.end == one.start && !after.endConfirmed)
        }
    }

    /// ws0 starts no night on it: an empty day would look like a day without study.
    @Test func anOverviewThatCannotReadThrows() async throws {
        let rig = Rig()
        rig.sessions.failNext(with: Refused())
        await #expect(throws: Refused.self) {
            try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
        }
    }

    /// While Start Night is open or a night runs, ws0's player refuses every start.
    @Test func aStartRefusedAtNightIsRecordedAndSilent() async throws {
        let rig = Rig()
        _ = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        rig.player.failNext(with: Refused())
        let cards = try await rig.tracker.start(app: .quizlet, mode: .alone)
        #expect(rig.player.playing == nil)
        let stored = try await rig.all()
        #expect(stored.count == 2 && stored.first?.end == rig.nine + 10 * minute)
        #expect(stored.last?.id == cards.id && stored.last?.end == nil)
        try await rig.run(9 * minute)
        #expect(rig.player.playing == nil)
        // The answer to the open question at night: saved, and still silent.
        rig.player.failNext(with: Refused())
        try await rig.tracker.confirm(subject: rig.math.id, for: cards.id)
        #expect(rig.player.playing == nil)
        #expect(try await rig.all().last?.subjectConfirmed == true)
    }

    /// Ryan closes Docs, opens Start Night, and looks at Docs again: the minutes stay in the plan.
    @Test func afterSettlingNothingIsContinued() async throws {
        for stopped in [true, false] {
            let rig = Rig()
            let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            try await rig.run(30 * minute)
            if stopped { try await rig.tracker.stop(app: .googleDocs) }
            try await rig.tracker.settle()
            let before = try await rig.all()
            rig.pass(minute)
            rig.player.failNext(with: Refused())
            let second = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(second.id != first.id, "\(stopped)")
            #expect(rig.player.playing == nil)
            #expect(try await rig.all().first == before.first, "\(stopped)")
            let overview = try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
            #expect(overview.usable.map(\.id) == (stopped ? [first.id] : []))
            // Later, a session that began after settling is continued as always.
            try await rig.tracker.stop(app: .googleDocs)
            rig.pass(minute)
            let third = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(third.id == second.id, "\(stopped)")
        }
    }

    /// Storage is full after a new start of the app: the answer about one session can't be saved,
    /// and neither can the stop of another. Both are kept.
    @Test func aStopIsKeptAlsoIfAnEarlierAnswerCannotBeSaved() async throws {
        let nine = Date(timeIntervalSince1970: 1_700_000_000)
        let docs = Rig.openSession(.googleDocs, start: nine - 3 * hour)
        let notes = Rig.openSession(.goodNotes, start: nine - 40 * minute)
        let rig = Rig(open: [docs, notes], refusedEnds: 3)
        await #expect(throws: (any Error).self) {
            try await rig.tracker.confirmEnd(of: docs.id, at: nine - 2 * hour)
        }
        let waiting = try await rig.tracker.overview(from: nine - 24 * hour, to: nine + hour)
        #expect(waiting.usable.contains { $0.id == docs.id && $0.end == nine - 2 * hour })
        await #expect(throws: (any Error).self) { try await rig.tracker.stop(app: .goodNotes) }
        rig.pass(hour)
        try await rig.tracker.check()
        let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
        let ends = [docs.id, notes.id].map { id in all.first { $0.id == id } }
        #expect(ends.map { $0?.end } == [nine - 2 * hour, nine])
        #expect(ends.allSatisfy { $0?.endConfirmed == true })
    }

    /// The store refused the end, but the tracker knows it.
    @Test func theOverviewShowsAnEndThatIsNotSavedYet() async throws {
        let rig = Rig()
        let session = try await rig.tracker.start(app: .paper, mode: .alone)
        try await rig.run(30 * minute)
        rig.sessions.failNext(with: Refused())
        await #expect(throws: (any Error).self) { try await rig.tracker.stop(app: nil) }
        let overview = try await rig.tracker.overview(from: rig.nine, to: rig.nine + hour)
        #expect(overview.running == nil && overview.needsEnd.isEmpty)
        #expect(overview.usable.map(\.id) == [session.id])
        #expect(overview.usable.first?.end == rig.nine + 30 * minute)
    }

    @Test func aContinuedSessionOfADeletedSubjectGetsANewGuess() async throws {
        let rig = Rig()
        let first = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        try await rig.subjects.delete(rig.math.id)
        let allDay = (1...7).map {
            WeeklySlot(weekday: $0, startMinute: 0, endMinute: 24 * 60)
        }
        let other = Subject(
            id: UUID(), name: "Other", signatureID: SignatureID(rawValue: "sig-b"), studyApps: [],
            schedule: allDay)
        try await rig.subjects.save(other)
        rig.pass(minute)
        let again = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        #expect(again.id == first.id && again.subjectID == other.id && !again.subjectConfirmed)
        #expect(rig.player.playing == other.signatureID)
    }
}

/// One session in the store can't be decoded.
@Suite struct DamagedSessionAcceptanceTests {
    private let nine = Date(timeIntervalSince1970: 1_700_000_000)

    /// Only its own week is lost: older and younger sessions still count for the guess and get
    /// their end.
    @Test func anOldDamagedSessionBlocksNothing() async throws {
        for days in [1.0, 10, 30, 400] {
            let older = Rig.openSession(.quizlet, start: nine - (days + 8) * 24 * hour)
            let younger = Rig.openSession(.quizlet, start: nine - 5 * hour)
            let rig = Rig(open: [older, younger], damaged: nine - days * 24 * hour)
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(session.start == nine, "\(days)")
            // The guess comes from two days ago, which is in the same week as one day ago.
            #expect((rig.player.playing != nil) == (days > 7), "\(days)")
            try await rig.run(10 * minute)
            let day = try await rig.tracker.overview(from: nine - 6 * hour, to: nine + hour)
            #expect(day.running?.id == session.id, "\(days)")
            #expect(day.needsEnd.map(\.id) == [younger.id], "\(days)")
            try await rig.tracker.stop(app: .googleDocs)
            try await rig.tracker.settle()
            let all = try await rig.sessions.sessions(from: .distantPast, to: .distantFuture)
            // In the damaged week itself it stays open, and the overview goes on asking.
            #expect((all.first { $0.id == younger.id }?.end != nil) == (days > 7), "\(days)")
            if days < 70 { #expect(all.first { $0.id == older.id }?.end != nil, "\(days)") }
        }
    }

    /// The phone is full, and another app's end still waits. The user stopped nothing, so there is
    /// nothing to report; the end isn't lost either.
    @Test func aStopWithNothingToStopReportsNoOldEnd() async throws {
        let rig = Rig(refusedEnds: 2)
        let past = try await rig.sessions.sessions(from: .distantPast, to: nine)
        let old = try #require(past.first { $0.app == .paper })
        try await rig.tracker.start(app: .quizlet, mode: .alone)
        let answer = nine - 46.5 * hour
        await #expect(throws: (any Error).self) {
            try await rig.tracker.confirmEnd(of: old.id, at: answer)
        }
        try await rig.tracker.stop(app: .googleDocs)
        #expect(rig.player.playing != nil)
        try await rig.tracker.check()
        let after = try await rig.sessions.sessions(from: .distantPast, to: nine)
        #expect(after.first { $0.id == old.id }?.end == answer)

        // After Start Night no session is running at all.
        let night = Rig(refusedEnds: 2)
        try await night.tracker.start(app: .googleDocs, mode: .alone)
        await #expect(throws: (any Error).self) { try await night.tracker.settle() }
        try await night.tracker.stop(app: .quizlet)
        try await night.tracker.check()
        #expect(try await night.all().allSatisfy { $0.end != nil })
    }

    /// Which session to end can't be known then. One that is running is known, and ends.
    @Test func aDamagedSessionOfTheLastHoursStopsOnlyABlindStop() async throws {
        let left = Rig.openSession(.googleDocs, start: nine - 30 * minute)
        let blind = Rig(open: [left], damaged: nine - hour)
        await #expect(throws: (any Error).self) { try await blind.tracker.stop(app: nil) }

        let rig = Rig()
        try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.run(10 * minute)
        try await rig.tracker.stop(app: .googleDocs)
        #expect(rig.player.playing == nil)
        #expect(try await rig.all().first?.end == nine + 10 * minute)
    }

    /// The study day begins at four, in the middle of a session. The screen must not say that nothing
    /// is running while the loop plays.
    @Test func aRunningSessionFromBeforeTheRangeIsNeverLeftOut() async throws {
        let damaged = nine - 3 * 24 * hour
        let rig = Rig(damaged: damaged)
        let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
        try await rig.tracker.confirm(subject: rig.math.id, for: session.id)
        try await rig.run(30 * minute)
        #expect(rig.player.playing != nil)
        let day = try await rig.tracker.overview(from: nine + 10 * minute, to: nine + 24 * hour)
        #expect(day.running?.id == session.id && day.needsEnd.isEmpty)

        // On the iPad, and iOS has ended the app meanwhile: only the store knows of it.
        let notes = Rig.openSession(.goodNotes, start: nine - 20 * minute)
        let relaunched = Rig(open: [notes], damaged: damaged)
        let after = try await relaunched.tracker.overview(
            from: nine - 10 * minute, to: nine + 24 * hour)
        #expect(after.running?.id == notes.id && after.needsEnd.isEmpty)
    }

    /// The choice that counts may lie in the week that can't be read. Silence is better than the
    /// sound of a subject from before.
    @Test func noGuessIsMadeFromBeforeADamagedWeek() async throws {
        for (days, guesses) in [(3.0, false), (30, true)] {
            let other = Subject(
                id: UUID(), name: "Other", signatureID: SignatureID(rawValue: "sig-b"),
                studyApps: [], schedule: [])
            let before = StudySession(
                id: UUID(), app: .googleDocs, subjectID: other.id, subjectConfirmed: true,
                mode: .alone, start: nine - 21 * 24 * hour, end: nine - 21 * 24 * hour + hour,
                endConfirmed: true)
            let rig = Rig(open: [before], damaged: nine - days * 24 * hour)
            try await rig.subjects.save(other)
            let session = try await rig.tracker.start(app: .googleDocs, mode: .alone)
            #expect(session.subjectID == (guesses ? rig.math.id : nil), "\(days)")
            #expect(rig.player.playing == (guesses ? rig.math.signatureID : nil), "\(days)")
        }
    }

    /// Never left out in silence: a plan or a report would be wrong without anyone knowing.
    @Test func aDamagedSessionInTheRangeIsThrown() async throws {
        let rig = Rig(damaged: nine - 30 * 24 * hour)
        await #expect(throws: Refused.self) {
            try await rig.tracker.overview(from: nine - 31 * 24 * hour, to: nine)
        }
        await #expect(throws: Refused.self) {
            try await rig.tracker.overview(
                from: nine - 30 * 24 * hour, to: nine - 29 * 24 * hour)
        }
    }

    /// The last hours decide whether a session is continued, so there nothing is left out.
    @Test func aDamagedSessionOfTheLastHoursStopsAStart() async throws {
        let rig = Rig(damaged: nine - hour)
        await #expect(throws: Refused.self) {
            try await rig.tracker.start(app: .googleDocs, mode: .alone)
        }
        #expect(rig.player.playing == nil)
        #expect(try await rig.all().isEmpty)
    }
}
