import SQLite3

/// Writes an SQLite file anew without the pages of deleted rows, then empties its `-wal` file.
///
/// Deleting rows leaves their text in both files, and SwiftData has no call for this, so it takes a
/// connection of its own. That Apple supports it beside SwiftData is not documented; the tests
/// search the files (task 2a in the ws1 log). VACUUM's working copy stays in memory, so that no
/// deleted text is written outside the store's folder.
///
/// - Throws: ``NightcueStoresError`` with SQLite's result code, for example 5 (busy) while another
///   connection reads. The deleted text may then still be there.
func vacuumAndTruncate(_ path: String) throws(NightcueStoresError) {
    var database: OpaquePointer?
    var code = sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil)
    if code == SQLITE_OK { code = sqlite3_busy_timeout(database, 100) }
    if code == SQLITE_OK {
        code = sqlite3_exec(database, "PRAGMA temp_store = MEMORY", nil, nil, nil)
    }
    if code == SQLITE_OK { code = sqlite3_exec(database, "VACUUM", nil, nil, nil) }
    if code == SQLITE_OK {
        code = sqlite3_wal_checkpoint_v2(database, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
    }
    let closed = sqlite3_close(database)
    if code == SQLITE_OK { code = closed }
    guard code == SQLITE_OK else { throw NightcueStoresError(.cleanUp, code: Int(code)) }
}

/// Whether another connection has the SQLite file open, also one that is just closing. False for a
/// file that is missing, damaged or can't be read.
func isInUse(_ path: String) -> Bool {
    var database: OpaquePointer?
    defer { sqlite3_close(database) }
    guard sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        return false
    }
    // With this mode the first read needs the file for itself.
    sqlite3_exec(database, "PRAGMA locking_mode = EXCLUSIVE", nil, nil, nil)
    return sqlite3_exec(database, "SELECT 1 FROM sqlite_master", nil, nil, nil) == SQLITE_BUSY
}

/// Runs one piece of work after the other, in the order they arrive. Each runs in a task of its own,
/// so it goes on if its caller is cancelled.
actor Turns {
    private var last: Task<Void, Never>?

    func run<Value: Sendable>(
        _ work: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let previous = last
        let turn = Task {
            await previous?.value
            return try await work()
        }
        last = Task { _ = await turn.result }
        return try await turn.value
    }
}
