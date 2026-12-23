import Foundation

/// A text that can be told apart from every other: random capital letters, repeated for a long one.
struct Mark: Hashable, Sendable {
    static let length = 24
    static let window = 8

    let label: String
    let letters: [UInt8]

    init(_ label: String) {
        self.label = label
        letters = (0..<Self.length).map { _ in UInt8.random(in: 65...90) }
    }

    /// The letters once.
    var short: String { String(decoding: letters, as: UTF8.self) }

    /// The letters again and again, at least 20,000 characters. Wherever SQLite splits it over
    /// pages, each page holds the letters many times.
    var long: String { String(repeating: short, count: 20_000 / Self.length + 1) }

    /// Every run of 8 letters in the text, as a number. Repeating the letters adds runs across the
    /// seam, which aren't needed to find the text.
    var windows: [UInt64] {
        (0...(Self.length - Self.window)).map { start in
            letters[start..<(start + Self.window)].reduce(0) { $0 << 8 | UInt64($1) }
        }
    }
}

/// How much of a text is in a file.
enum Trace: Hashable, Sendable {
    case whole
    case part
}

/// What is in one file: its size, and each mark that left something.
struct FileTraces: Sendable {
    let path: String
    let size: Int
    let found: [String: Trace]
}

enum ByteSearch {
    /// Searches every file under `folder`, hidden ones too, for each mark in UTF-8 and UTF-16.
    static func traces(of marks: [Mark], under folder: URL) throws -> [FileTraces] {
        var owner: [UInt64: Int] = [:]
        for (index, mark) in marks.enumerated() {
            for window in mark.windows { owner[window] = index }
        }
        var result: [FileTraces] = []
        for path in try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted() {
            let url = folder.appending(path: path)
            var isFolder: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder),
                !isFolder.boolValue
            else { continue }
            let data = try Data(contentsOf: url)
            var found: [String: Trace] = [:]
            for (index, seen) in windows(in: data, owner: owner) {
                let isWhole = seen.isSuperset(of: marks[index].windows)
                found[marks[index].label] = isWhole ? .whole : .part
            }
            result.append(FileTraces(path: path, size: data.count, found: found))
        }
        return result
    }

    /// The windows found, by mark. Step 1 reads UTF-8. Step 2 reads every second byte, from the
    /// first and from the second, which finds UTF-16 in both byte orders at any position.
    private static func windows(in data: Data, owner: [UInt64: Int]) -> [Int: Set<UInt64>] {
        var seen: [Int: Set<UInt64>] = [:]
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for (first, step) in [(0, 1), (0, 2), (1, 2)] {
                var last: UInt64 = 0
                var run = 0
                var position = first
                while position < bytes.count {
                    let byte = bytes[position]
                    position += step
                    guard byte >= 65, byte <= 90 else {
                        run = 0
                        continue
                    }
                    last = last << 8 | UInt64(byte)
                    run += 1
                    if run >= Mark.window, let index = owner[last] {
                        seen[index, default: []].insert(last)
                    }
                }
            }
        }
        return seen
    }
}
