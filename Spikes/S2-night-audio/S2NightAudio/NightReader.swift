import Foundation
import Synchronization

/// The rows of a night that are on disk.
struct SavedRows: Equatable, Sendable {
    var count = 0
    /// The time in the last row.
    var last: Date?
}

/// Reads back what is on disk, for the screen. Writes nothing. Works on a queue of its own, so a slow disk
/// holds up neither the night nor the screen.
final class NightReader: Sendable {
    enum Found: Equatable, Sendable {
        case rows(SavedRows)
        /// How many nights have a file with something in it. Nil if the folder can't be read.
        case nights(Int?)
    }

    private struct Place {
        var url: URL?
        /// The end of the last whole row that was counted.
        var offset: UInt64 = 0
        var rows = SavedRows()
    }

    private let queue = DispatchQueue(label: "night-reader")
    private let place = Mutex(Place())
    private let folder: URL

    init(folder: URL) { self.folder = folder }

    /// Reads the rows of this file, or without one the number of nights. Calls `done` on its own queue.
    func look(at file: URL?, done: @escaping @Sendable (Found) -> Void) {
        queue.async { [self] in
            done(file.map { .rows(rows(in: $0)) } ?? .nights(nights()))
        }
    }

    /// Reads only what is new since the last look, as a night has several megabytes.
    func rows(in url: URL) -> SavedRows {
        place.withLock { place in
            if place.url != url { place = Place(url: url) }
            do {
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                // It got shorter: a write that failed halfway was taken back.
                if try file.seekToEnd() < place.offset { place = Place(url: url) }
                try file.seek(toOffset: place.offset)
                let new = try file.readToEnd() ?? Data()
                // A row that isn't whole yet waits for the next look.
                guard let end = new.lastIndex(of: UInt8(ascii: "\n")) else { return place.rows }
                let lines = new[..<end].split(
                    separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
                place.rows.count += lines.count
                place.rows.last = lines.last.flatMap(Self.time)
                place.offset += UInt64(new.distance(from: new.startIndex, to: end) + 1)
            } catch {
                // No file, or none that can be read: nothing is known to be saved.
                place = Place()
            }
            return place.rows
        }
    }

    private static func time(of line: Data) -> Date? {
        let fields = line.split(separator: UInt8(ascii: ","), maxSplits: 2)
        guard fields.count == 3 else { return nil }
        return Double(String(decoding: fields[1], as: UTF8.self))
            .map(Date.init(timeIntervalSince1970:))
    }

    func nights() -> Int? {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.fileSizeKey]
            ).filter {
                try $0.lastPathComponent.hasPrefix("night-") && $0.pathExtension == "csv"
                    && $0.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 > 0
            }.count
        } catch CocoaError.fileReadNoSuchFile {
            // The first night makes the folder.
            return 0
        } catch {
            return nil
        }
    }
}
