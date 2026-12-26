import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import SQLite3
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let day = 86_400.0

private enum Table: String {
    case nights = "ZNIGHTRECORD"
    case sessions = "ZSESSIONRECORD"
    /// The field for finding and sorting.
    var date: String { self == .nights ? "ZNIGHT" : "ZSTART" }
}

private func run(_ statement: String, in folder: URL) throws {
    var connection: OpaquePointer?
    defer { sqlite3_close(connection) }
    let file = try database(under: folder)
    try #require(
        sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
    sqlite3_busy_timeout(connection, 10_000)
    try #require(sqlite3_exec(connection, statement, nil, nil, nil) == SQLITE_OK)
}

/// Cuts the end off a field, so that it can't be decoded but the rest of its text is still there.
/// The rows count from 0, in the order in which they were saved. The store has to be closed.
private func damage(_ table: Table, _ row: Int, field: String = "ZCONTENT", in folder: URL)
    async throws
{
    try await untilClosed(try database(under: folder))
    try run(
        """
        UPDATE \(table.rawValue) SET \(field) = substr(\(field), 1, length(\(field)) - 1)
        WHERE Z_PK = (SELECT Z_PK FROM \(table.rawValue) ORDER BY Z_PK LIMIT 1 OFFSET \(row))
        """, in: folder)
}

private func night(_ number: Int, signature: String = "sig-01") -> NightSummary {
    let start = nine + Double(number) * day
    let id = SignatureID(rawValue: signature)
    return NightSummary(
        plan: NightPlan(
            night: start, cued: [SubjectWeight(subjectID: UUID(), signatureID: id, weight: 1)],
            uncuedControl: nil, isAdaptationNight: false,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -42.5)),
        lightsOut: start + 600, sleepOnset: nil, cues: [], stops: [.windowEnded],
        healthStages: [])
}

/// Three nights and three sessions, a day apart, saved in this order. The store is closed after. Only the
/// second night has the signature.
private func fill(_ folder: URL, signature: String = "sig-01") async throws {
    let stores = try await NightcueStores(folder: folder)
    for number in 0..<3 {
        try await stores.nights.save(night(number, signature: number == 1 ? signature : "sig-01"))
        let time = nine + Double(number) * day
        let session = try await stores.sessions.begin(app: .paper, mode: .alone, at: time)
        try await stores.sessions.finish(session.id, at: time + 1_800, confirmed: true)
    }
}

extension NightcueStores {
    fileprivate func nightDates() async throws -> [Date] {
        try await nights.nights(last: 365).map(\.plan.night)
    }
    fileprivate func sessionDates() async throws -> [Date] {
        try await sessions.sessions(from: .distantPast, to: .distantFuture).map(\.start)
    }
}

private let allDates = [nine, nine + day, nine + 2 * day]

/// A night or a session that can't be read is named, and only that one is deleted when Ryan says so.
@Suite(.serialized) struct DamagedEntryAcceptanceTests {
    @Test func aHealthyStoreHasNone() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        #expect(try await NightcueStores(folder: folder).damagedEntries().isEmpty)
        try await fill(folder)
        #expect(try await NightcueStores(folder: folder).damagedEntries().isEmpty)
    }

    @Test func eachIsNamedAndOnlyTheChosenOneGoes() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        try await damage(.nights, 1, in: folder)
        try await damage(.sessions, 0, in: folder)
        try await damage(.sessions, 2, in: folder)

        let stores = try await NightcueStores(folder: folder)
        let found = try await stores.damagedEntries()
        #expect(found.filter { $0.kind == .night }.map(\.date) == [nine + day])
        #expect(found.filter { $0.kind == .session }.map(\.date) == [nine, nine + 2 * day])
        #expect(Set(found.map(\.id)).count == 3)
        #expect(try await stores.damagedEntries().map(\.id) == found.map(\.id))
        // Looking deletes nothing.
        await #expect(throws: (any Error).self) { try await stores.nightDates() }

        try await stores.delete(try #require(found.first { $0.kind == .night }))
        #expect(try await stores.nightDates() == [nine, nine + 2 * day])
        #expect(try await stores.damagedEntries().map(\.kind) == [.session, .session])

        let last = try #require(found.last { $0.kind == .session })
        try await stores.delete(last)
        #expect(try await stores.damagedEntries().map(\.date) == [nine])
        try await stores.delete(try #require(try await stores.damagedEntries().first))
        #expect(try await stores.sessionDates() == [nine + day])
        #expect(try await stores.nightDates() == [nine, nine + 2 * day])
    }

    /// The content says it, so nothing is lost and nothing is offered.
    @Test(arguments: [0, 1, 2])
    func anEntryWithOnlyItsDateDamagedIsReadFromItsContent(row: Int) async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        try await damage(.nights, row, field: Table.nights.date, in: folder)
        try await damage(.sessions, row, field: Table.sessions.date, in: folder)
        let stores = try await NightcueStores(folder: folder)
        #expect(try await stores.nightDates() == allDates)
        #expect(try await stores.nights.nights(last: 1).map(\.plan.night) == [nine + 2 * day])
        #expect(try await stores.sessionDates() == allDates)
        #expect(try await stores.damagedEntries().isEmpty)
    }

    /// Else the night would be there twice, and the cue time it has used could be counted from the old
    /// record. The other nights stay as they are.
    @Test func savingANightWithADamagedDateReplacesIt() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        for row in 0..<3 {
            try await damage(.nights, row, field: Table.nights.date, in: folder)
        }
        let stores = try await NightcueStores(folder: folder)
        for minute in 1...2 {
            var changed = night(1)
            changed.lightsOut += Double(minute) * 60
            try await stores.nights.save(changed)
            let all = try await stores.nights.nights(last: 365)
            #expect(all.map(\.plan.night) == allDates)
            #expect(
                all.map(\.lightsOut) == [night(0).lightsOut, changed.lightsOut, night(2).lightsOut])
        }
        // One that isn't there yet, beside the damaged ones.
        try await stores.nights.save(night(3))
        #expect(try await stores.nightDates() == allDates + [nine + 3 * day])
    }

    @Test func anEntryThatNobodyCanDateIsNamedWithoutADate() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        for table in [Table.nights, .sessions] {
            try await damage(table, 1, in: folder)
            try await damage(table, 1, field: table.date, in: folder)
        }
        let stores = try await NightcueStores(folder: folder)
        let found = try await stores.damagedEntries()
        #expect(Set(found.map(\.kind)) == [.night, .session] && found.count == 2)
        #expect(found.allSatisfy { $0.date == nil })
        for entry in found { try await stores.delete(entry) }
        #expect(try await stores.nightDates() == [nine, nine + 2 * day])
        #expect(try await stores.sessionDates() == [nine, nine + 2 * day])
    }

    /// The night was saved again between the question and the answer.
    @Test func anEntryThatCanBeReadAgainStays() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        try await damage(.nights, 1, in: folder)
        let stores = try await NightcueStores(folder: folder)
        let entry = try #require(try await stores.damagedEntries().first)
        try await stores.nights.save(night(1))
        await #expect(throws: (any Error).self) { try await stores.delete(entry) }
        #expect(try await stores.nightDates() == allDates)
        // Else the app would say at the next start that a deletion was cut short.
        #expect(await !stores.isCleanUpDue())
    }

    /// Two taps, or two screens. The rows after it must not move into its place.
    @Test func deletingItTwiceDeletesOne() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        try await damage(.nights, 2, in: folder)
        let stores = try await NightcueStores(folder: folder)
        let entry = try #require(try await stores.damagedEntries().first)
        try await stores.delete(entry)
        try await stores.nights.save(night(3))
        try await stores.delete(entry)
        #expect(try await stores.nightDates() == [nine, nine + day, nine + 3 * day])
    }

    /// Its row has the same number in both stores.
    @Test func anEntryOfAnotherStoreDeletesNothing() async throws {
        let (folder, other) = (newFolder(), newFolder())
        defer {
            remove(folder)
            remove(other)
        }
        for each in [folder, other] {
            try await fill(each)
            try await damage(.nights, 1, in: each)
        }
        let entry = try #require(try await NightcueStores(folder: other).damagedEntries().first)
        let stores = try await NightcueStores(folder: folder)
        try? await stores.delete(entry)
        #expect(try await stores.damagedEntries().map(\.date) == [nine + day])
    }

    @Test func nothingOfItIsLeftInTheFilesOrShown() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        try await fill(folder, signature: name)
        try await damage(.nights, 1, in: folder)
        let stores = try await NightcueStores(folder: folder)
        let entry = try #require(try await stores.damagedEntries().first)
        var shown = ""
        dump(entry, to: &shown)
        #expect(!"\(entry) \(String(reflecting: entry)) \(shown)".contains(name))

        #expect(try !files(holding: name, under: folder).isEmpty)
        try await stores.delete(entry)
        #expect(try files(holding: name, under: folder).isEmpty)
        #expect(await !stores.isCleanUpDue())
        #expect(try await stores.nightDates() == [nine, nine + 2 * day])
    }

    /// Then nobody knows what is damaged, and nothing may be offered.
    @Test(arguments: ["ZNIGHTRECORD", "ZSESSIONRECORD"])
    func aStoreThatCanNotBeReadNamesNothing(table: String) async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await fill(folder)
        try await damage(.nights, 1, in: folder)
        try await damage(.sessions, 1, in: folder)
        let stores = try await NightcueStores(folder: folder)
        try run("DROP TABLE \(table)", in: folder)
        await #expect(throws: (any Error).self) { try await stores.damagedEntries() }
    }

    /// The tracker had an end for the session, which the store refused as it couldn't read it.
    @Test func theTrackerGoesOnAfterwards() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let id: UUID
        do {
            let stores = try await NightcueStores(folder: folder)
            id = try await stores.sessions.begin(app: .quizlet, mode: .alone, at: nine - 3_600).id
        }
        try await damage(.sessions, 0, in: folder)
        let stores = try await NightcueStores(folder: folder)
        let clock = FakeClock(now: nine)
        let zero = ContinuousClock.now
        let tracker = SessionTracker(
            subjects: stores.subjects, sessions: stores.sessions, player: FakeStudySoundPlayer(),
            clock: clock, uptime: { zero + .seconds(clock.now.timeIntervalSince(nine)) },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
        await #expect(throws: (any Error).self) {
            try await tracker.confirmEnd(of: id, at: nine - 1_800)
        }
        await #expect(throws: (any Error).self) { try await tracker.settle() }
        try await stores.delete(try #require(try await stores.damagedEntries().first))
        try await tracker.settle()
        try await tracker.start(app: .googleDocs, mode: .alone)
        clock.advance(by: 600)
        try await tracker.stop(app: .googleDocs)
        #expect(try await stores.sessionDates() == [nine])
    }
}
