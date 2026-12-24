import Foundation
import NightcueCore
import NightcueSessions
import SQLite3
import Testing

/// How many changes SwiftData still remembers, read from Core Data's own table in the file.
private func rememberedChanges(under folder: URL) throws -> Int {
    var connection: OpaquePointer?
    defer { sqlite3_close(connection) }
    let file = try database(under: folder)
    try #require(
        sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
    // An opening that was just let go may still be closing.
    sqlite3_busy_timeout(connection, 2_000)
    var query: OpaquePointer?
    defer { sqlite3_finalize(query) }
    let count = "SELECT COUNT(*) FROM ACHANGE"
    try #require(sqlite3_prepare_v2(connection, count, -1, &query, nil) == SQLITE_OK)
    try #require(sqlite3_step(query) == SQLITE_ROW)
    return Int(sqlite3_column_int64(query, 0))
}

@Suite(.serialized) struct StoreSizeAcceptanceTests {
    /// A night is saved up to once a minute, so its history would grow for as long as the app is
    /// used.
    @Test func openingForgetsOldChangesAndKeepsWhatWasSaved() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let subject = UUID()
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        do {
            let stores = try await NightcueStores(folder: folder)
            for value in 1...30 {
                try await stores.selfChecks.save(
                    SelfCheckScore(subjectID: subject, date: day, score: Double(value)))
            }
        }
        // Else this test looks at the wrong table and proves nothing.
        try #require(try rememberedChanges(under: folder) >= 30)

        let again = try await NightcueStores(folder: folder)
        #expect(try rememberedChanges(under: folder) == 0)
        #expect(again.wasCleanUpDueAtOpening == false)
        let kept = try await again.selfChecks.scores(from: day, to: day + 1)
        #expect(kept == [SelfCheckScore(subjectID: subject, date: day, score: 30)])
    }
}
