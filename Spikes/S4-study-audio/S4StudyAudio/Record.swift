import Foundation
import Observation

/// The rows, on the screen and in one text file outside backups. File protection stays the default, so
/// that rows can be written while the phone is locked.
@MainActor @Observable final class Record {
    private(set) var rows: [String] = []
    /// Whether a row is missing in the file.
    private(set) var hasTrouble = false
    private let file: URL

    init(file: URL) {
        self.file = file
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        rows = text.split(separator: "\n").map(String.init)
    }

    /// Seconds since the start of the run. Never a clock time.
    func add(_ time: Double, _ text: String, phone: String) {
        add(.seconds(time), text, phone: phone)
    }

    func add(_ moment: Probe.Moment, _ text: String, phone: String) {
        let time =
            switch moment {
            case .seconds(let time):
                String(format: "%.2f s", locale: Locale(identifier: "en_US_POSIX"), time)
            case .duringCheck: moment.description
            }
        let row = "\(time)  \(text)  [\(phone)]"
        rows.append(row)
        do { try write(Data((row + "\n").utf8)) } catch { hasTrouble = true }
    }

    func delete() {
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
            rows = []
            hasTrouble = false
        } catch { hasTrouble = true }
    }

    private func write(_ data: Data) throws {
        if !FileManager.default.fileExists(atPath: file.path) {
            // The folder leaves backups before there is anything in it.
            var folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try Data().write(to: file, options: .withoutOverwriting)
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }
}
