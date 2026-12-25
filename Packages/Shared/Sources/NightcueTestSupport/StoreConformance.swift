#if DEBUG

import Foundation
import NightcueCore

/// Not a whole second, so that a store which drops fractions is caught. A `Double` holds .25 exactly.
private let base = Date(timeIntervalSince1970: 1_700_000_000.25)
private let minute: TimeInterval = 60
private let hour: TimeInterval = 3_600
private let sigA = SignatureID(rawValue: "sig-01")
private let sigB = SignatureID(rawValue: "sig-02")

// MARK: Subjects

/// Checks that a ``SubjectStore`` follows docs/CONTRACTS.md.
public enum SubjectStoreConformance {
    /// Returns every rule the store breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new, empty store each time it is called. The suite deletes
    ///   everything in it, so never pass a store that holds real data.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any SubjectStore
    ) async -> [Violation] {
        let report = Report.forStore()
        let math = Subject(
            id: UUID(), name: "MATH 239", signatureID: sigA, studyApps: [.goodNotes, .quizlet],
            schedule: [
                WeeklySlot(weekday: 2, startMinute: 600, endMinute: 650),
                WeeklySlot(weekday: 4, startMinute: 600, endMinute: 650),
            ])
        let art = Subject(id: UUID(), name: "ART 1", signatureID: sigB, studyApps: [], schedule: [])

        /// Compares without order, which the contract doesn't promise.
        @Sendable func expectAll(
            _ rule: String, _ what: String, in store: any SubjectStore, _ expected: [Subject]
        ) async throws {
            let all = try await report.run(rule, "all() \(what)") { try await store.all() }
            report.expect(
                rule, "all() \(what)", all.count == expected.count && Set(all) == Set(expected),
                "\(expected) in any order", got: all)
        }

        await report.group("subject.empty", make) { store in
            try await expectAll("subject.empty", "on a new store", in: store, [])
        }
        await report.group("subject.save", make) { store in
            for subject in [math, art] {
                try await report.run("subject.save", "save") { try await store.save(subject) }
            }
            try await expectAll("subject.save", "after two saves", in: store, [math, art])
        }
        await report.group("subject.replace", make) { store in
            var renamed = math
            renamed.name = "MATH 240"
            renamed.signatureID = sigB
            renamed.studyApps = [.paper]
            renamed.schedule = []
            for subject in [math, art, renamed] {
                try await report.run("subject.replace", "save") { try await store.save(subject) }
            }
            try await expectAll(
                "subject.replace", "after saving the same id again", in: store, [renamed, art])
        }
        await report.group("subject.delete", make) { store in
            for subject in [math, art] {
                try await report.run("subject.delete", "save") { try await store.save(subject) }
            }
            try await report.run("subject.delete", "delete") { try await store.delete(math.id) }
            try await expectAll("subject.delete", "after deleting one of two", in: store, [art])
        }
        await report.group("subject.deleteUnknown", make) { store in
            let rule = "subject.deleteUnknown"
            try await report.run(rule, "delete on an empty store") {
                try await store.delete(UUID())
            }
            try await report.run(rule, "save") { try await store.save(math) }
            try await report.run(rule, "delete with an unknown id") {
                try await store.delete(UUID())
            }
            try await expectAll(rule, "after deleting an unknown id", in: store, [math])
        }
        await report.group("subject.deleteAll", make) { store in
            let rule = "subject.deleteAll"
            for subject in [math, art] {
                try await report.run(rule, "save") { try await store.save(subject) }
            }
            try await report.run(rule, "deleteAll") { try await store.deleteAll() }
            try await expectAll(rule, "after deleteAll", in: store, [])
            try await report.run(rule, "save after deleteAll") { try await store.save(art) }
            try await expectAll(rule, "after deleteAll and a save", in: store, [art])
        }
        return report.violations
    }
}

// MARK: Study sessions

/// Checks that a ``StudySessionStore`` follows docs/CONTRACTS.md.
///
/// The sessions are chosen so that a store with study rules of its own keeps them all: each lasts 10
/// minutes to 2 hours, starts are at least 1 hour apart, each is finished before the next begins,
/// and neighbours use different apps. They are not always begun in time order.
public enum StudySessionStoreConformance {
    /// Returns every rule the store breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new, empty store each time it is called. The suite deletes
    ///   everything in it, so never pass a store that holds real data.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any StudySessionStore
    ) async -> [Violation] {
        let report = Report.forStore()
        let far = (from: base.addingTimeInterval(-1_000 * hour), to: base + 1_000 * hour)

        @Sendable func all(_ rule: String, _ store: any StudySessionStore) async throws
            -> [StudySession]
        {
            try await report.run(rule, "sessions") {
                try await store.sessions(from: far.from, to: far.to)
            }
        }
        /// Begins a session and finishes it 30 minutes later.
        @Sendable func add(
            _ rule: String, _ store: any StudySessionStore, _ app: StudyApp, at start: Date,
            confirmed: Bool = true
        ) async throws -> StudySession {
            let session = try await report.run(rule, "begin") {
                try await store.begin(app: app, mode: .alone, at: start)
            }
            try await finish(rule, store, session, after: 30, confirmed: confirmed)
            return session
        }
        @Sendable func finish(
            _ rule: String, _ store: any StudySessionStore, _ session: StudySession,
            after minutes: Double, confirmed: Bool = true
        ) async throws {
            try await report.run(rule, "finish") {
                try await store.finish(
                    session.id, at: session.start + minutes * minute, confirmed: confirmed)
            }
        }

        await report.group("session.empty", make) { store in
            report.expectEqual(
                "session.empty", "sessions on a new store", try await all("session.empty", store),
                [])
        }
        await report.group("session.begin", make) { store in
            let rule = "session.begin"
            var ids: Set<UUID> = []
            let kinds: [(StudyApp, ListeningMode)] = [(.googleDocs, .overMusic), (.paper, .alone)]
            for (index, kind) in kinds.enumerated() {
                let start = base + Double(index) * hour
                let session = try await report.run(rule, "begin") {
                    try await store.begin(app: kind.0, mode: kind.1, at: start)
                }
                report.expectEqual(rule, "the new session's app", session.app, kind.0)
                report.expectEqual(rule, "the new session's mode", session.mode, kind.1)
                report.expectEqual(rule, "the new session's start", session.start, start)
                report.expectEqual(rule, "the new session's end", session.end, nil)
                report.expectEqual(
                    rule, "the new session's endConfirmed", session.endConfirmed, false)
                report.expectEqual(
                    rule, "the new session's subjectConfirmed", session.subjectConfirmed, false)
                report.expect(
                    rule, "the new session's id", ids.insert(session.id).inserted, "a new id",
                    got: "one used before")
                let stored = try await all(rule, store).first { $0.id == session.id }
                report.expectEqual(rule, "the stored running session", stored, session)
                try await finish(rule, store, session, after: 30)
            }
        }
        await report.group("session.finish", make) { store in
            let rule = "session.finish"
            var expected = try await add(rule, store, .quizlet, at: base)
            expected.end = base + 30 * minute
            expected.endConfirmed = true
            report.expectEqual(
                rule, "sessions after finish", try await all(rule, store), [expected])

            // The usual order: the subject is known before the session ends. The subject is confirmed
            // and the end is not, so a store that mixes them up is caught.
            let second = try await report.run(rule, "begin") {
                try await store.begin(app: .goodNotes, mode: .overMusic, at: base + hour)
            }
            let subject = UUID()
            try await report.run(rule, "assign") {
                try await store.assign(subject: subject, to: second.id, confirmed: true)
            }
            try await finish(rule, store, second, after: 40.5, confirmed: false)
            var changed = second
            changed.subjectID = subject
            changed.subjectConfirmed = true
            changed.end = base + hour + 40.5 * minute
            changed.endConfirmed = false
            report.expectEqual(
                rule, "a session after begin, assign and finish",
                try await all(rule, store).first { $0.id == second.id }, changed)
        }
        await report.group("session.finishReplaces", make) { store in
            let rule = "session.finishReplaces"
            let session = try await add(rule, store, .quizlet, at: base, confirmed: false)
            // The last one is the user confirming an estimate: only the flag changes.
            for (minutes, confirmed) in [(20.0, true), (45, false), (45, true)] {
                try await finish(rule, store, session, after: minutes, confirmed: confirmed)
                let what = "after finishing again at \(minutes) min, confirmed: \(confirmed)"
                let sessions = try await all(rule, store)
                report.expectEqual(
                    rule, "end times \(what)", sessions.map(\.end), [base + minutes * minute])
                report.expectEqual(
                    rule, "endConfirmed \(what)", sessions.map(\.endConfirmed), [confirmed])
            }
        }
        await report.group("session.endBeforeStart", make) { store in
            let rule = "session.endBeforeStart"
            let session = try await report.run(rule, "begin") {
                try await store.begin(app: .paper, mode: .alone, at: base)
            }
            let halfAnHour = base + 30 * minute
            for (end, confirmed) in [(nil, false), (halfAnHour, false), (halfAnHour, true)] {
                if end != nil {
                    try await finish(rule, store, session, after: 30, confirmed: confirmed)
                }
                // Comparing dates with >= lets a time through that is not a number.
                let refused = [
                    ("before the start", base - 10 * minute),
                    ("at a time that is not a number", Date(timeIntervalSince1970: .nan)),
                ]
                for (when, time) in refused {
                    for flag in [true, false] {
                        let what = "finish \(when), confirmed: \(flag)"
                        try await report.refuse(rule, what, StoreError.endBeforeStart) {
                            try await store.finish(session.id, at: time, confirmed: flag)
                        }
                        let sessions = try await all(rule, store)
                        report.expectEqual(
                            rule, "end times after a refused \(what)", sessions.map(\.end), [end])
                        report.expectEqual(
                            rule, "endConfirmed after a refused \(what)",
                            sessions.map(\.endConfirmed), [confirmed])
                    }
                }
            }
        }
        await report.group("session.assign", make) { store in
            let rule = "session.assign"
            let first = try await add(rule, store, .goodNotes, at: base, confirmed: false)
            let second = try await add(rule, store, .quizlet, at: base + hour, confirmed: true)
            // Each flag for the subject on each flag for the end, on one session and then the other.
            for (session, confirmed) in [
                (first, false), (first, true), (second, false), (second, true),
            ] {
                let subject = UUID()
                let before = try await all(rule, store)
                try await report.run(rule, "assign") {
                    try await store.assign(subject: subject, to: session.id, confirmed: confirmed)
                }
                let sessions = try await all(rule, store)
                let changed = sessions.first { $0.id == session.id }
                let endConfirmed = session.id == second.id
                let what =
                    "after assign(confirmed: \(confirmed)), with endConfirmed \(endConfirmed)"
                report.expectEqual(rule, "subject \(what)", changed?.subjectID, subject)
                report.expectEqual(
                    rule, "subjectConfirmed \(what)", changed?.subjectConfirmed, confirmed)
                report.expectEqual(
                    rule, "end \(what)", changed?.end, session.start + 30 * minute)
                report.expectEqual(
                    rule, "endConfirmed \(what)", changed?.endConfirmed, endConfirmed)
                report.expectEqual(
                    rule, "the other session \(what)", sessions.filter { $0.id != session.id },
                    before.filter { $0.id != session.id })
            }
        }
        await report.group("session.unknownID", make) { store in
            let rule = "session.unknownID"
            _ = try await add(rule, store, .goodNotes, at: base)
            let before = try await all(rule, store)
            try await report.refuse(rule, "finish, unknown id", StoreError.notFound) {
                try await store.finish(UUID(), at: base + hour, confirmed: true)
            }
            try await report.refuse(rule, "assign, unknown id", StoreError.notFound) {
                try await store.assign(subject: UUID(), to: UUID(), confirmed: true)
            }
            report.expectEqual(
                rule, "sessions after the refused calls", try await all(rule, store), before)
        }
        await report.group("session.range", make) { store in
            let rule = "session.range"
            let first = try await add(rule, store, .goodNotes, at: base)
            let second = try await add(rule, store, .quizlet, at: base + hour)
            let cases: [(String, Date, Date, [UUID])] = [
                ("from one start to the next", base, base + hour, [first.id]),
                (
                    "ending just after the second start", base, base + hour + 1,
                    [first.id, second.id]
                ),
                ("from the second start", base + hour, base + 2 * hour, [second.id]),
                ("beginning during the first session", base + minute, base + hour, []),
                ("before both", base - hour, base, []),
            ]
            for (what, from, to, expected) in cases {
                let found = try await report.run(rule, "sessions") {
                    try await store.sessions(from: from, to: to)
                }
                report.expectEqual(
                    rule, "ids of sessions in a range \(what)", found.map(\.id), expected)
            }
        }
        await report.group("session.order", make) { store in
            let rule = "session.order"
            for (app, hours) in [(StudyApp.paper, 4.0), (.goodNotes, 0), (.quizlet, 2)] {
                _ = try await add(rule, store, app, at: base + hours * hour)
            }
            report.expectEqual(
                rule, "starts of three sessions begun out of order",
                try await all(rule, store).map(\.start), [base, base + 2 * hour, base + 4 * hour])
        }
        await report.group("session.deleteAll", make) { store in
            let rule = "session.deleteAll"
            _ = try await add(rule, store, .goodNotes, at: base)
            _ = try await add(rule, store, .quizlet, at: base + hour)
            try await report.run(rule, "deleteAll") { try await store.deleteAll() }
            report.expectEqual(rule, "sessions after deleteAll", try await all(rule, store), [])
            let next = try await add(rule, store, .paper, at: base + 2 * hour)
            report.expectEqual(
                rule, "ids after deleteAll and a new session",
                try await all(rule, store).map(\.id), [next.id])
        }
        return report.violations
    }
}

// MARK: Nights

/// Checks that a ``NightLogStore`` follows docs/CONTRACTS.md.
public enum NightLogStoreConformance {
    /// Returns every rule the store breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new, empty store each time it is called. The suite deletes
    ///   everything in it, so never pass a store that holds real data.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any NightLogStore
    ) async -> [Violation] {
        let report = Report.forStore()

        @Sendable func save(
            _ rule: String, _ store: any NightLogStore, _ nights: [NightSummary]
        ) async throws {
            for night in nights {
                try await report.run(rule, "save") { try await store.save(night) }
            }
        }
        @Sendable func last(_ rule: String, _ store: any NightLogStore, _ count: Int) async throws
            -> [NightSummary]
        {
            try await report.run(rule, "nights(last: \(count))") {
                try await store.nights(last: count)
            }
        }
        let (one, two, three) = (summary(day: 1), summary(day: 2), summary(day: 3))
        @Sendable func dates(_ nights: [NightSummary]) -> [Date] { nights.map(\.plan.night) }

        await report.group("night.empty", make) { store in
            let found = try await last("night.empty", store, 10)
            report.expectEqual("night.empty", "nights on a new store", dates(found), [])
        }
        await report.group("night.save", make) { store in
            // Without sleep: no onset, no uncued control, and nothing played.
            var sleepless = two
            sleepless.sleepOnset = nil
            sleepless.plan.uncuedControl = nil
            sleepless.plan.isAdaptationNight = true
            sleepless.plan.cued = []
            sleepless.cues = []
            sleepless.stops = []
            sleepless.healthStages = []
            for (what, night) in [("a full night", one), ("a night without sleep", sleepless)] {
                try await save("night.save", store, [night])
                let found = try await last("night.save", store, 1)
                report.expectEqual(
                    "night.save", "\(what), as stored", found.map(json), [json(night)])
            }
        }
        await report.group("night.replace", make) { store in
            var again = two
            again.stops = [.userEnded]
            again.cues = []
            again.plan.ceiling = DBFS(value: -50)
            try await save("night.replace", store, [one, two, again])
            let found = try await last("night.replace", store, 10)
            report.expectEqual(
                "night.replace", "nights after saving the same plan.night again",
                found.map(json), [json(one), json(again)])
        }
        await report.group("night.order", make) { store in
            try await save("night.order", store, [two, three, one])
            let found = try await last("night.order", store, 10)
            report.expectEqual(
                "night.order", "dates of nights saved out of order", dates(found),
                dates([one, two, three]))
        }
        await report.group("night.latest", make) { store in
            try await save("night.latest", store, [two, three, one])
            for (count, expected) in [(1, [three]), (2, [two, three]), (3, [one, two, three])] {
                let found = try await last("night.latest", store, count)
                // Sorted, so that a store with the wrong order breaks only night.order.
                report.expectEqual(
                    "night.latest", "dates in nights(last: \(count)) of 3, sorted",
                    dates(found).sorted(), dates(expected))
            }
        }
        await report.group("night.nonPositiveCount", make) { store in
            try await save("night.nonPositiveCount", store, [one, two])
            for count in [0, -1] {
                let found = try await last("night.nonPositiveCount", store, count)
                report.expectEqual(
                    "night.nonPositiveCount", "dates in nights(last: \(count))", dates(found), [])
            }
        }
        await report.group("night.deleteAll", make) { store in
            let rule = "night.deleteAll"
            try await save(rule, store, [one, two])
            try await report.run(rule, "deleteAll") { try await store.deleteAll() }
            report.expectEqual(
                rule, "nights after deleteAll", dates(try await last(rule, store, 10)), [])
            try await save(rule, store, [three])
            report.expectEqual(
                rule, "nights after deleteAll and a save", dates(try await last(rule, store, 10)),
                dates([three]))
        }
        return report.violations
    }

    /// A night with something in every field.
    private static func summary(day: Double) -> NightSummary {
        let night = base + day * 24 * hour
        let onset = night + 4 * hour
        return NightSummary(
            plan: NightPlan(
                night: night,
                cued: [
                    SubjectWeight(subjectID: UUID(), signatureID: sigA, weight: 0.75),
                    SubjectWeight(subjectID: UUID(), signatureID: sigB, weight: 0.25),
                ],
                uncuedControl: UUID(), isAdaptationNight: false,
                controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
                cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -42.5)),
            lightsOut: onset - 600, sleepOnset: onset,
            cues: [
                CueEvent(
                    time: onset + 1_000, signatureID: sigA, level: DBFS(value: -45), pDeep: 0.875),
                CueEvent(
                    time: onset + 1_010.5, signatureID: sigB, level: DBFS(value: -45.5),
                    pDeep: 0.9375),
                CueEvent(
                    time: onset + 1_021.25, signatureID: sigA, level: DBFS(value: -48), pDeep: 1),
            ],
            stops: [.stirring, .windowEnded, .stirring],
            healthStages: [
                SleepStageInterval(start: onset, end: onset + 900, stage: .core),
                SleepStageInterval(start: onset + 900, end: onset + 2_700, stage: .deep),
            ])
    }

    /// The whole night as text, because `NightSummary` is not `Equatable`. It holds no `Set`, so
    /// equal nights give equal text.
    private static func json(_ night: NightSummary) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        do {
            return String(decoding: try encoder.encode(night), as: UTF8.self)
        } catch {
            return "a night that can't be encoded: \(error)"
        }
    }
}

// MARK: Self-check scores

/// Checks that a ``SelfCheckStore`` follows docs/CONTRACTS.md.
public enum SelfCheckStoreConformance {
    /// Returns every rule the store breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new, empty store each time it is called. The suite deletes
    ///   everything in it, so never pass a store that holds real data.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any SelfCheckStore
    ) async -> [Violation] {
        let report = Report.forStore()
        let (math, art) = (UUID(), UUID())
        // Scores are dated to the start of a local day.
        let calendar = Calendar.current
        let days = (0..<4).map {
            calendar.startOfDay(for: base + (Double($0) * 24 + 12) * hour)
        }

        @Sendable func save(
            _ rule: String, _ store: any SelfCheckStore, _ scores: [SelfCheckScore]
        ) async throws {
            for score in scores {
                try await report.run(rule, "save") { try await store.save(score) }
            }
        }
        @Sendable func scores(
            _ rule: String, _ store: any SelfCheckStore, _ from: Date, _ to: Date
        ) async throws -> [SelfCheckScore] {
            try await report.run(rule, "scores") { try await store.scores(from: from, to: to) }
        }
        @Sendable func score(_ subject: SubjectID, _ day: Int, _ value: Double) -> SelfCheckScore {
            SelfCheckScore(subjectID: subject, date: days[day], score: value)
        }

        await report.group("score.empty", make) { store in
            report.expectEqual(
                "score.empty", "scores on a new store",
                try await scores("score.empty", store, days[0], days[3]), [])
        }
        await report.group("score.save", make) { store in
            // Same day with different subjects, and same subject on different days: all are kept.
            let saved = [score(math, 0, 0.25), score(art, 0, 0.5), score(math, 1, 0.75)]
            try await save("score.save", store, saved)
            let found = try await scores("score.save", store, days[0], days[3])
            report.expect(
                "score.save", "scores after three saves",
                found.count == 3 && Set(found) == Set(saved), "\(saved)", got: found)
        }
        await report.group("score.replace", make) { store in
            try await save("score.replace", store, [score(math, 0, 0.25), score(math, 0, 0.75)])
            report.expectEqual(
                "score.replace", "scores after saving the same subject and date twice",
                try await scores("score.replace", store, days[0], days[3]), [score(math, 0, 0.75)])
        }
        await report.group("score.range", make) { store in
            try await save("score.range", store, [score(math, 0, 0.25), score(math, 1, 0.5)])
            let cases: [(String, Date, Date, [Double])] = [
                ("from one date to the next", days[0], days[1], [0.25]),
                ("ending just after the second date", days[0], days[1] + 1, [0.25, 0.5]),
                ("from the second date", days[1], days[2], [0.5]),
                ("after both", days[1] + 1, days[3], []),
            ]
            for (what, from, to, expected) in cases {
                report.expectEqual(
                    "score.range", "scores in a range \(what), sorted",
                    try await scores("score.range", store, from, to).map(\.score).sorted(),
                    expected)
            }
        }
        await report.group("score.order", make) { store in
            try await save(
                "score.order", store,
                [score(math, 2, 0.75), score(math, 0, 0.25), score(math, 1, 0.5)])
            report.expectEqual(
                "score.order", "scores saved out of order",
                try await scores("score.order", store, days[0], days[3]).map(\.score),
                [0.25, 0.5, 0.75])
        }
        await report.group("score.deleteAll", make) { store in
            let rule = "score.deleteAll"
            try await save(rule, store, [score(math, 0, 0.25), score(art, 1, 0.5)])
            try await report.run(rule, "deleteAll") { try await store.deleteAll() }
            report.expectEqual(
                rule, "scores after deleteAll", try await scores(rule, store, days[0], days[3]), [])
            try await save(rule, store, [score(art, 2, 0.5)])
            report.expectEqual(
                rule, "scores after deleteAll and a save",
                try await scores(rule, store, days[0], days[3]), [score(art, 2, 0.5)])
        }
        return report.violations
    }
}

#endif
