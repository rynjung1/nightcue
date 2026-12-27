import Foundation
import NightcueCore
import NightcueSessions
import SQLite3
import Testing

private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let day = 86_400.0

/// A night whose content is longer than a page of the file.
private func night(_ number: Int) -> NightSummary {
    let start = nine + Double(number) * day
    let id = SignatureID(rawValue: "sig-01")
    return NightSummary(
        plan: NightPlan(
            night: start, cued: [], uncuedControl: nil, isAdaptationNight: false,
            controlSignature: id, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800,
            ceiling: DBFS(value: -42.5)),
        lightsOut: start + 600, sleepOnset: nil,
        cues: (0..<100).map {
            CueEvent(
                time: start + 2_400 + Double($0) * 10, signatureID: id, level: DBFS(value: -45),
                pDeep: 0.875)
        }, stops: [.windowEnded], healthStages: [])
}

private struct Row: Equatable {
    let kind: DamagedEntry.Kind
    let date: Data
    let content: Data
}

/// The nights and sessions as SQLite gives them, by table and number. Nil if it can't.
private func rows(in file: URL) -> [String: Row]? {
    var connection: OpaquePointer?
    defer { sqlite3_close(connection) }
    guard sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        return nil
    }
    var found: [String: Row] = [:]
    for (kind, table, date) in [
        (DamagedEntry.Kind.night, "ZNIGHTRECORD", "ZNIGHT"),
        (.session, "ZSESSIONRECORD", "ZSTART"),
    ] {
        var query: OpaquePointer?
        defer { sqlite3_finalize(query) }
        let text = "SELECT Z_PK, \(date), ZCONTENT FROM \(table)"
        guard sqlite3_prepare_v2(connection, text, -1, &query, nil) == SQLITE_OK else { return nil }
        while true {
            let step = sqlite3_step(query)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { return nil }
            found["\(table) \(sqlite3_column_int64(query, 0))"] = Row(
                kind: kind, date: bytes(1, of: query), content: bytes(2, of: query))
        }
    }
    return found
}

private func bytes(_ column: Int32, of query: OpaquePointer?) -> Data {
    guard let start = sqlite3_column_blob(query, column) else { return Data() }
    return Data(bytes: start, count: Int(sqlite3_column_bytes(query, column)))
}

/// As the store keeps a date in its field.
private func field(of date: Date) -> Data {
    withUnsafeBytes(of: date.timeIntervalSinceReferenceDate.bitPattern.bigEndian) { Data($0) }
}

@Suite(.serialized) struct DamagedPageAcceptanceTests {
    /// Damages one page of the file after the other. Either the store can't be read and names nothing,
    /// or it names what SQLite gives with another content than before, and nothing else.
    @Test(.disabled("waits for task 2e"), arguments: [UInt8(0), 0x5A])
    func aDamagedPageNeverMakesAHealthyEntryLookDamaged(
        filler: UInt8
    ) async throws {
        let original = newFolder()
        defer { remove(original) }
        do {
            let stores = try await NightcueStores(folder: original)
            for number in 0..<6 {
                try await stores.nights.save(night(number))
                for part in 0..<10 {
                    let time = nine + Double(number) * day + Double(part) * 3_600
                    let session = try await stores.sessions.begin(
                        app: .paper, mode: .alone, at: time)
                    try await stores.sessions.finish(session.id, at: time + 60, confirmed: true)
                }
            }
        }
        let file = try database(under: original)
        try await untilClosed(file)
        let healthy = try #require(rows(in: file))
        try #require(healthy.count == 66)
        let bytes = try Data(contentsOf: file)
        let size = Int(bytes[16]) << 8 | Int(bytes[17])
        try #require(size >= 512 && bytes.count / size > 10)

        var (unreadable, named) = (0, 0)
        for page in 0..<(bytes.count / size) {
            let folder = newFolder()
            defer { remove(folder) }
            try FileManager.default.copyItem(at: original, to: folder)
            let copy = try database(under: folder)
            var damaged = bytes
            damaged.replaceSubrange(
                page * size..<(page + 1) * size, with: Data(repeating: filler, count: size))
            try damaged.write(to: copy)
            guard let stores = try? await NightcueStores(folder: folder),
                let found = try? await stores.damagedEntries()
            else {
                unreadable += 1
                continue
            }
            let now = try #require(rows(in: copy), "page \(page)")
            #expect(Set(now.keys) == Set(healthy.keys), "page \(page)")
            // As they were before the damage.
            let changed = healthy.filter { now[$0.key]?.content != $0.value.content }.map(\.value)
            for kind in [DamagedEntry.Kind.night, .session] {
                let (of, from) = (
                    found.filter { $0.kind == kind }, changed.filter { $0.kind == kind }
                )
                #expect(of.count <= from.count, "page \(page)")
                // The damage often takes the date too. Then no date is right, but a wrong one isn't:
                // tonight's record could pass for an old one.
                for date in of.compactMap(\.date) {
                    #expect(from.contains { $0.date == field(of: date) }, "page \(page): \(date)")
                }
            }
            named += found.count
        }
        // Else this test proves nothing.
        #expect(unreadable > 0 && named > 0)
    }
}
