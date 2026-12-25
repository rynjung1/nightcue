import Foundation
import SQLite3
import Testing

/// A new folder path for one test. Nothing is there yet: the store makes the folder itself.
func newFolder() -> URL {
    FileManager.default.temporaryDirectory
        .appending(path: "NightcueStoresTests")
        .appending(path: UUID().uuidString)
}

func remove(_ folder: URL) { try? FileManager.default.removeItem(at: folder) }

/// A made-up name of 24 random letters, so that finding it in a file can't be chance.
func unusualName() -> String {
    String(decoding: (0..<24).map { _ in UInt8.random(in: 65...90) }, as: UTF8.self)
}

/// Every file under the folder, hidden ones too.
func files(under folder: URL) throws -> [URL] {
    try FileManager.default.subpathsOfDirectory(atPath: folder.path)
        .map { folder.appending(path: $0) }
        .filter { !$0.hasDirectoryPath && !isFolder($0) }
}

private func isFolder(_ url: URL) -> Bool {
    var folder: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &folder)
        && folder.boolValue
}

/// The files that hold the text, in UTF-8 or UTF-16.
func files(holding text: String, under folder: URL) throws -> [String] {
    let forms = [String.Encoding.utf8, .utf16LittleEndian, .utf16BigEndian]
        .compactMap { text.data(using: $0) }
    return try files(under: folder).filter { file in
        let data = try Data(contentsOf: file)
        return forms.contains { data.range(of: $0) != nil }
    }.map(\.lastPathComponent)
}

/// The files that hold the id, as bytes or as text.
func files(holding id: UUID, under folder: URL) throws -> [String] {
    let bytes = withUnsafeBytes(of: id.uuid) { Data($0) }
    let raw = try files(under: folder).filter {
        try Data(contentsOf: $0).range(of: bytes) != nil
    }.map(\.lastPathComponent)
    return try raw + files(holding: id.uuidString, under: folder)
        + files(holding: id.uuidString.lowercased(), under: folder)
}

/// The SQLite file of the store.
func database(under folder: URL) throws -> URL {
    try #require(
        files(under: folder).first {
            try Data(contentsOf: $0).prefix(15) == Data("SQLite format 3".utf8)
        }, "No SQLite file in the store's folder")
}

/// Waits until no connection has the file open. SQLite closes a moment after the last store is let go,
/// and writes to the file as it does. So wait before a test damages, removes or compares it.
func untilClosed(_ file: URL) async throws {
    let deadline = ContinuousClock.now + .seconds(120)
    while try isOpenSomewhere(file) {
        try #require(ContinuousClock.now < deadline, "The store is still open")
        try await Task.sleep(for: .milliseconds(5))
    }
}

private func isOpenSomewhere(_ file: URL) throws -> Bool {
    var connection: OpaquePointer?
    defer { sqlite3_close(connection) }
    let opened = sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil)
    try #require(opened == SQLITE_OK)
    // With this mode the first read needs the file for itself.
    sqlite3_exec(connection, "PRAGMA locking_mode = EXCLUSIVE", nil, nil, nil)
    let read = sqlite3_exec(connection, "SELECT 1 FROM sqlite_master", nil, nil, nil)
    try #require(read == SQLITE_OK || read == SQLITE_BUSY)
    return read == SQLITE_BUSY
}

/// Another connection in the middle of reading, which holds up the clean-up after a delete.
final class OpenReader {
    private var connection: OpaquePointer?

    init(_ file: URL) throws {
        let opened = sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil)
        try #require(opened == SQLITE_OK)
        let reading = sqlite3_exec(
            connection, "BEGIN; SELECT * FROM sqlite_master", nil, nil, nil)
        try #require(reading == SQLITE_OK)
    }

    func close() {
        sqlite3_exec(connection, "COMMIT", nil, nil, nil)
        sqlite3_close(connection)
        connection = nil
    }

    deinit { sqlite3_close(connection) }
}
