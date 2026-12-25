import Foundation
import NightcueCore
import SQLite3
import SwiftData
import Testing

@testable import NightcueSessions

// Records in the format of the first version, byte for byte. A later version has to read them:
// don't change these texts to make a test pass.

private let subjectID = "11111111-2222-3333-4444-555555555555"

private let subjectBytes = """
    {"id":"11111111-2222-3333-4444-555555555555","name":"MATH 239",\
    "schedule":[{"endMinute":650,"startMinute":600,"weekday":2}],\
    "signatureID":"sig-01","studyApps":["googleDocs"]}
    """

private let nightBytes = """
    {"cues":[{"level":{"value":-45.5},"pDeep":"nan","signatureID":"sig-01","time":721700100.25}],\
    "healthStages":[{"end":721701000,"stage":"deep","start":721700000}],\
    "lightsOut":721699000,\
    "plan":{"ceiling":{"value":"-inf"},"controlSignature":"sig-control","cueInterval":10,\
    "cueWindow":[900,10800],\
    "cued":[{"signatureID":"sig-01","subjectID":"11111111-2222-3333-4444-555555555555",\
    "weight":1}],\
    "isAdaptationNight":false,"maxCueTime":1800,"night":721692800.25,\
    "uncuedControl":"11111111-2222-3333-4444-555555555555"},\
    "sleepOnset":721699200,"stops":["windowEnded"]}
    """

private let scoreBytes = """
    {"date":721692800,"score":0.75,"subjectID":"11111111-2222-3333-4444-555555555555"}
    """

private let sessionBytes = """
    {"app":"googleDocs","end":721694600.5,"endConfirmed":true,\
    "id":"66666666-7777-8888-9999-AAAAAAAAAAAA","mode":"overMusic","start":721692800.25,\
    "subjectConfirmed":false,"subjectID":"11111111-2222-3333-4444-555555555555"}
    """

private func night(at start: Date) -> NightSummary {
    NightSummary(
        plan: NightPlan(
            night: start, cued: [], uncuedControl: nil, isAdaptationNight: true,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -40)),
        lightsOut: start, sleepOnset: nil, cues: [], stops: [], healthStages: [])
}

@Suite struct RecordTests {
    private func withFolder(_ test: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await test(folder)
    }

    // MARK: The first version's format

    @Test func readsASubjectOfTheFirstVersion() async throws {
        let id = try #require(UUID(uuidString: subjectID))
        let expected = Subject(
            id: id, name: "MATH 239", signatureID: SignatureID(rawValue: "sig-01"),
            studyApps: [.googleDocs],
            schedule: [WeeklySlot(weekday: 2, startMinute: 600, endMinute: 650)])
        #expect(try RecordCoding.encode(expected) == Data(subjectBytes.utf8))
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            try await file.write { context in
                let record = try SubjectRecord(expected)
                record.content = Data(subjectBytes.utf8)
                context.insert(record)
            }
            #expect(try await StoredSubjects(file: file).all() == [expected])
        }
    }

    @Test func readsANightOfTheFirstVersion() async throws {
        let id = try #require(UUID(uuidString: subjectID))
        let start = Date(timeIntervalSinceReferenceDate: 721_692_800.25)
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            try await file.write { context in
                let record = try NightRecord(night(at: start))
                record.content = Data(nightBytes.utf8)
                context.insert(record)
            }
            let found = try #require(try await StoredNights(file: file).nights(last: 1).first)
            #expect(found.plan.night == start)
            #expect(found.plan.ceiling.value == -.infinity)
            #expect(found.plan.cueWindow == 900...10_800)
            #expect(found.plan.cued.map(\.subjectID) == [id])
            #expect(found.plan.uncuedControl == id)
            #expect(found.sleepOnset == Date(timeIntervalSinceReferenceDate: 721_699_200))
            #expect(found.cues.first?.pDeep.isNaN == true)
            #expect(found.cues.first?.level == DBFS(value: -45.5))
            #expect(found.stops == [.windowEnded])
            #expect(found.healthStages.map(\.stage) == [.deep])
            // Every field is in the bytes, so writing it again gives the same.
            #expect(try RecordCoding.encode(found) == Data(nightBytes.utf8))
        }
    }

    @Test func readsAScoreOfTheFirstVersion() async throws {
        let id = try #require(UUID(uuidString: subjectID))
        let expected = SelfCheckScore(
            subjectID: id, date: Date(timeIntervalSinceReferenceDate: 721_692_800), score: 0.75)
        #expect(try RecordCoding.encode(expected) == Data(scoreBytes.utf8))
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            try await file.write { context in
                let record = try ScoreRecord(expected)
                record.content = Data(scoreBytes.utf8)
                context.insert(record)
            }
            let found = try await StoredScores(file: file)
                .scores(from: expected.date, to: expected.date + 1)
            #expect(found == [expected])
        }
    }

    @Test func readsASessionOfTheFirstVersion() async throws {
        let start = Date(timeIntervalSinceReferenceDate: 721_692_800.25)
        let id = try #require(UUID(uuidString: "66666666-7777-8888-9999-AAAAAAAAAAAA"))
        let subject = try #require(UUID(uuidString: subjectID))
        let expected = StudySession(
            id: id, app: .googleDocs, subjectID: subject,
            subjectConfirmed: false, mode: .overMusic, start: start,
            end: Date(timeIntervalSinceReferenceDate: 721_694_600.5), endConfirmed: true)
        #expect(try RecordCoding.encode(expected) == Data(sessionBytes.utf8))
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            try await file.write { context in
                let record = try SessionRecord(expected)
                record.content = Data(sessionBytes.utf8)
                context.insert(record)
            }
            let store = StoredSessions(file: file)
            #expect(try await store.sessions(from: start, to: start + 1) == [expected])
        }
    }

    /// So a field that a later version adds has to be optional, or old records can't be read.
    @Test func aRecordWithoutAFieldThrows() async throws {
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            try await file.write { context in
                let record = try NightRecord(night(at: .now))
                record.content = Data(
                    nightBytes.replacing("\"lightsOut\":721699000,", with: "").utf8)
                context.insert(record)
            }
            let error = await #expect(throws: NightcueStoresError.self) {
                try await StoredNights(file: file).nights(last: 1)
            }
            #expect(error?.step == .read)
        }
    }

    // MARK: An older store

    @Test func opensAStoreMadeWithTheSubjectsAlone() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let subject = Subject(
                id: UUID(), name: mark.long, signatureID: SignatureID(rawValue: "sig-01"),
                studyApps: [], schedule: [])
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                let container = try ModelContainer(
                    for: Schema([SubjectRecord.self]),
                    configurations: ModelConfiguration(
                        url: StoreFolder(url: folder).database, cloudKitDatabase: .none))
                let context = ModelContext(container)
                context.insert(try SubjectRecord(subject))
                try context.save()
            }
            let stores = try await NightcueStores(folder: folder)
            #expect(try await stores.subjects.all() == [subject])
            let start = Date.now
            try await stores.nights.save(night(at: start))
            #expect(try await stores.nights.nights(last: 1).map(\.plan.night) == [start])

            // The change of format left no copy with the name in it.
            #expect(try ByteSearch.traces(of: [mark], under: folder).contains { !$0.found.isEmpty })
            try await stores.subjects.deleteAll()
            let traces = try ByteSearch.traces(of: [mark], under: folder)
            #expect(traces.filter { !$0.found.isEmpty }.map(\.path) == [])
            #expect(
                Set(traces.map(\.path)) == [
                    "nightcue.store", "nightcue.store-shm", "nightcue.store-wal",
                ])
        }
    }

    @Test func opensAStoreMadeBeforeThereWereSessions() async throws {
        try await withFolder { folder in
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            let subject = Subject(
                id: UUID(), name: "One", signatureID: SignatureID(rawValue: "sig-01"),
                studyApps: [], schedule: [])
            let score = SelfCheckScore(subjectID: subject.id, date: start, score: 0.5)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                let container = try ModelContainer(
                    for: Schema([SubjectRecord.self, NightRecord.self, ScoreRecord.self]),
                    configurations: ModelConfiguration(
                        url: StoreFolder(url: folder).database, cloudKitDatabase: .none))
                let context = ModelContext(container)
                context.insert(try SubjectRecord(subject))
                context.insert(try NightRecord(night(at: start)))
                context.insert(try ScoreRecord(score))
                try context.save()
            }
            let session: StudySession
            do {
                let stores = try await NightcueStores(folder: folder)
                session = try await stores.sessions.begin(app: .paper, mode: .alone, at: start)
            }
            let stores = try await NightcueStores(folder: folder)
            #expect(try await stores.sessions.sessions(from: start, to: start + 1) == [session])
            #expect(try await stores.subjects.all() == [subject])
            #expect(try await stores.nights.nights(last: 5).map(\.plan.night) == [start])
            #expect(try await stores.selfChecks.scores(from: start, to: start + 1) == [score])
        }
    }

    // MARK: Sessions

    /// Minutes count only with a confirmed end, so an estimate must stay one.
    @Test func onlyFinishingChangesWhetherAnEndIsConfirmed() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).sessions
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            for confirmed in [false, true] {
                let one = try await store.begin(app: .paper, mode: .alone, at: start)
                try await store.finish(one.id, at: start + 60, confirmed: confirmed)
                try await store.assign(subject: UUID(), to: one.id, confirmed: !confirmed)
                await #expect(throws: StoreError.endBeforeStart) {
                    try await store.finish(one.id, at: start - 1, confirmed: !confirmed)
                }
                let again = try await NightcueStores(folder: folder).sessions
                let found = try await again.sessions(from: start, to: start + 1)
                    .first { $0.id == one.id }
                #expect(found?.end == start + 60)
                #expect(found?.endConfirmed == confirmed)
                #expect(found?.subjectConfirmed == !confirmed)
            }
        }
    }

    @Test func sessionsWithOddStarts() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).sessions
            let seconds: [Double] = [.nan, -.infinity, -1.5, 0, 1e9, .infinity]
            var ids: [UUID] = []
            for one in seconds {
                let start = Date(timeIntervalSinceReferenceDate: one)
                let session = try await store.begin(app: .paper, mode: .alone, at: start)
                let end = Date(timeIntervalSinceReferenceDate: .infinity)
                try await store.finish(session.id, at: end, confirmed: one < 1e8)
                // An end that isn't a number is refused for each of them.
                await #expect(throws: StoreError.endBeforeStart) {
                    try await store.finish(
                        session.id, at: Date(timeIntervalSinceReferenceDate: .nan), confirmed: true)
                }
                ids.append(session.id)
            }
            let found = try await store.sessions(from: .distantPast, to: .distantFuture)
            // The start that isn't a number counts as the distant past.
            #expect(found.map(\.id) == [ids[0], ids[2], ids[3], ids[4]])
            #expect(found.allSatisfy { $0.end?.timeIntervalSinceReferenceDate == .infinity })
            #expect(found.map(\.endConfirmed) == [false, true, true, false])
        }
    }

    @Test func twoOpeningsChangeTheSameSessions() async throws {
        try await withFolder { folder in
            let one = try await NightcueStores(folder: folder).sessions
            let other = try await NightcueStores(folder: folder).sessions
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            let subject = UUID()
            var begun: [StudySession] = []
            for number in 0..<100 {
                begun.append(
                    try await one.begin(app: .paper, mode: .alone, at: start + Double(number)))
            }
            // Each changes other fields, so a change made from an old read would undo the other's.
            try await withThrowingTaskGroup(of: Void.self) { group in
                for session in begun {
                    group.addTask {
                        try await one.finish(session.id, at: start + 1_000, confirmed: true)
                    }
                    group.addTask {
                        try await other.assign(subject: subject, to: session.id, confirmed: true)
                    }
                }
                try await group.waitForAll()
            }
            let found = try await other.sessions(from: start, to: start + 100)
            #expect(found.map(\.id) == begun.map(\.id))
            #expect(found.allSatisfy { $0.end == start + 1_000 && $0.endConfirmed })
            #expect(found.allSatisfy { $0.subjectID == subject && $0.subjectConfirmed })
        }
    }

    @Test func onlyTheSessionsInTheRangeAreDecoded() async throws {
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            let store = StoredSessions(file: file)
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            let broken = try await store.begin(app: .paper, mode: .alone, at: start)
            let good = try await store.begin(app: .paper, mode: .alone, at: start + 1)
            try await file.write { context in
                for record in try context.fetch(FetchDescriptor<SessionRecord>())
                where record.id == RecordCoding.bytes(of: broken.id) {
                    record.content = Data("broken".utf8)
                }
            }
            #expect(try await store.sessions(from: start + 1, to: start + 2) == [good])
            await #expect(throws: NightcueStoresError.self) {
                try await store.sessions(from: start, to: start + 2)
            }
        }
    }

    // MARK: Dates and ids as bytes

    @Test func datesAndIdsAsBytes() throws {
        let id = try #require(UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0EFF"))
        #expect(RecordCoding.bytes(of: id) == Data(Array(0...14) + [255]))
        let seconds: [Double] = [
            0, 1, -1, 721_692_800.123456, -86_400.75, .infinity, -.infinity,
            .leastNonzeroMagnitude, .greatestFiniteMagnitude,
        ]
        for date in seconds.map(Date.init(timeIntervalSinceReferenceDate:)) + [.distantPast] {
            let bytes = RecordCoding.bytes(of: date)
            #expect(bytes.count == 8)
            #expect(try RecordCoding.date(from: bytes) == date)
        }
        // The first version's format.
        let one = Date(timeIntervalSinceReferenceDate: 1)
        #expect(RecordCoding.bytes(of: one) == Data([0x3F, 0xF0, 0, 0, 0, 0, 0, 0]))
        let (zero, minusZero) = (
            Date(timeIntervalSinceReferenceDate: 0), Date(timeIntervalSinceReferenceDate: -0.0)
        )
        #expect(RecordCoding.bytes(of: zero) == RecordCoding.bytes(of: minusZero))
        let notANumber = Date(timeIntervalSinceReferenceDate: .nan)
        #expect(RecordCoding.bytes(of: notANumber) == RecordCoding.bytes(of: .distantPast))
        for count in [0, 7, 9] {
            #expect(throws: CocoaError.self) {
                try RecordCoding.date(from: Data(repeating: 1, count: count))
            }
        }
    }

    @Test func scoresInARangeWithOddDatesAndDatesBefore2001() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).selfChecks
            let id = UUID()
            // Shuffled, and around zero, where the bytes of dates sort differently from the dates.
            let seconds: [Double] = [
                -.infinity, -1e9, -86_400.5, -1, 0, 0.5, 1, 86_400, 1e9, .infinity,
            ]
            func score(_ one: Double) -> SelfCheckScore {
                SelfCheckScore(
                    subjectID: id, date: Date(timeIntervalSinceReferenceDate: one), score: 0.5)
            }
            for one in seconds.shuffled() { try await store.save(score(one)) }
            for (from, to) in [(-1.0, 1.0), (-1e9, 0), (0, .infinity), (-.infinity, 1e9), (1, 1)] {
                let found = try await store.scores(
                    from: Date(timeIntervalSinceReferenceDate: from),
                    to: Date(timeIntervalSinceReferenceDate: to))
                #expect(found == seconds.filter { $0 >= from && $0 < to }.map(score))
            }
        }
    }

    @Test func manyScoresInOneRange() async throws {
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            let scores = (0..<2_000).map {
                SelfCheckScore(
                    subjectID: UUID(), date: Date(timeIntervalSinceReferenceDate: Double($0) * 60),
                    score: Double($0))
            }
            try await file.write { context in
                for one in scores.shuffled() { context.insert(try ScoreRecord(one)) }
            }
            let found = try await StoredScores(file: file)
                .scores(from: .distantPast, to: scores[1_999].date)
            #expect(found == Array(scores.dropLast()))
        }
    }

    @Test func aNightSavedManyTimesIsTheSameAfterAnOpeningThatTrims() async throws {
        try await withFolder { folder in
            var last = night(at: Date(timeIntervalSinceReferenceDate: 721_692_800))
            do {
                let store = try await NightcueStores(folder: folder).nights
                for number in 1...200 {
                    last.cues.append(
                        CueEvent(
                            time: last.lightsOut + Double(number),
                            signatureID: SignatureID(rawValue: "sig-01"), level: DBFS(value: -45.5),
                            pDeep: 0.75))
                    try await store.save(last)
                }
            }
            let found = try await NightcueStores(folder: folder).nights.nights(last: 2)
            #expect(try found.map(RecordCoding.encode) == [RecordCoding.encode(last)])
        }
    }

    /// So a night that isn't asked for costs little, and can't make the others unreadable.
    @Test func onlyTheNightsAskedForAreDecoded() async throws {
        try await withFolder { folder in
            let file = try await StoreFile.open(folder)
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            let nights = (0..<3).map { night(at: start + Double($0) * 86_400) }
            try await file.write { context in
                let broken = try NightRecord(nights[0])
                broken.content = Data("broken".utf8)
                context.insert(broken)
            }
            let store = StoredNights(file: file)
            for one in nights.dropFirst() { try await store.save(one) }
            #expect(
                try await store.nights(last: 2).map(\.plan.night) == nights[1...].map(\.plan.night))
            await #expect(throws: NightcueStoresError.self) { try await store.nights(last: 3) }
        }
    }

    // MARK: Odd values and failures

    @Test func keepsNightsWithOddDates() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).nights
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800.123456)
            for date in [Double.nan, .infinity, -.infinity] {
                try await store.save(night(at: Date(timeIntervalSinceReferenceDate: date)))
            }
            try await store.save(night(at: start))
            var odd = night(at: Date(timeIntervalSinceReferenceDate: .nan))
            odd.lightsOut = Date(timeIntervalSinceReferenceDate: .nan)
            try await store.save(odd)
            let found = try await store.nights(last: .max).map(\.plan.night)
            #expect(found.count == 4)
            #expect(found.contains(start))
            #expect(found.contains { $0.timeIntervalSinceReferenceDate.isNaN })
            #expect(found.last == Date(timeIntervalSinceReferenceDate: .infinity))
        }
    }

    @Test func savingANightAgainReplacesItAmongMany() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).nights
            // Dates with many digits, as `Date.now` has.
            let nights = (0..<100).map { night(at: Date(timeIntervalSinceNow: Double($0) / 7)) }
            for one in nights + nights.shuffled() { try await store.save(one) }
            let found = try await store.nights(last: 200)
            #expect(found.map(\.plan.night) == nights.map(\.plan.night))
        }
    }

    @Test func aFailedSaveOfANightOrAScoreChangesNothing() async throws {
        try await withFolder { folder in
            let stores = try await NightcueStores(folder: folder)
            let start = Date(timeIntervalSinceReferenceDate: 721_692_800)
            let score = SelfCheckScore(subjectID: UUID(), date: start, score: 0.25)
            try await stores.nights.save(night(at: start))
            try await stores.selfChecks.save(score)

            var database: OpaquePointer?
            let path = StoreFolder(url: folder).database.path
            try #require(
                sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
            defer { sqlite3_close(database) }
            func forEachTrigger(_ statement: (String, String, String) -> String) throws {
                for table in ["ZNIGHTRECORD", "ZSCORERECORD"] {
                    for event in ["INSERT", "UPDATE"] {
                        let text = statement("stop\(table)\(event)", event, table)
                        try #require(sqlite3_exec(database, text, nil, nil, nil) == SQLITE_OK)
                    }
                }
            }
            try forEachTrigger {
                "CREATE TRIGGER \($0) BEFORE \($1) ON \($2) "
                    + "BEGIN SELECT abs(-9223372036854775808); END"
            }
            var changed = night(at: start)
            changed.stops = [.userEnded]
            for one in [changed, night(at: start + 86_400)] {
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await stores.nights.save(one)
                }
                #expect(error?.step == .write)
            }
            for (date, value) in [(start, 0.5), (start + 86_400, 0.75)] {
                let new = SelfCheckScore(subjectID: score.subjectID, date: date, score: value)
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await stores.selfChecks.save(new)
                }
                #expect(error?.step == .write)
            }
            try forEachTrigger { name, _, _ in "DROP TRIGGER \(name)" }

            let nights = try await stores.nights.nights(last: 5)
            #expect(nights.map(\.plan.night) == [start])
            #expect(nights.map(\.stops) == [[]])
            let scores = try await stores.selfChecks.scores(from: start, to: .distantFuture)
            #expect(scores == [score])
            // And it works on.
            try await stores.nights.save(changed)
            #expect(try await stores.nights.nights(last: 5).map(\.stops) == [[.userEnded]])
        }
    }
}
