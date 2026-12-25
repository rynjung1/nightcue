import Foundation
import NightcueCore
import NightcueSessions
import SQLite3
import Testing

/// The columns of the store's own tables, without Core Data's, as "table.column type".
private func columns(under folder: URL) throws -> [(name: String, type: String)] {
    var connection: OpaquePointer?
    defer { sqlite3_close(connection) }
    let file = try database(under: folder)
    try #require(
        sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
    // An opening that was just let go may still be closing.
    sqlite3_busy_timeout(connection, 2_000)
    var query: OpaquePointer?
    defer { sqlite3_finalize(query) }
    let text = """
        SELECT t.name || '.' || c.name, c.type FROM sqlite_master t, pragma_table_info(t.name) c
        WHERE t.type = 'table' AND t.name LIKE 'Z%RECORD'
        AND c.name NOT IN ('Z_PK', 'Z_ENT', 'Z_OPT')
        """
    try #require(sqlite3_prepare_v2(connection, text, -1, &query, nil) == SQLITE_OK)
    var found: [(name: String, type: String)] = []
    while sqlite3_step(query) == SQLITE_ROW {
        let name = try #require(sqlite3_column_text(query, 0))
        let type = try #require(sqlite3_column_text(query, 1))
        found.append((String(cString: name), String(cString: type)))
    }
    return found
}

@Suite struct StoredFieldsAcceptanceTests {
    /// Core Data writes the values of a refused row to the system log, but of bytes only the length.
    @Test func everyFieldIsBytes() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let stores = try await NightcueStores(folder: folder)
        #expect(try await stores.subjects.all().isEmpty)
        let found = try columns(under: folder)
        // Else this test looks at the wrong tables and proves nothing.
        for table in ["ZSUBJECTRECORD", "ZSESSIONRECORD", "ZNIGHTRECORD", "ZSCORERECORD"] {
            try #require(found.contains { $0.name == "\(table).ZCONTENT" })
        }
        for column in found { #expect(column.type == "BLOB", "\(column.name)") }
    }
}
