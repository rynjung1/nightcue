import Foundation

/// One text file for each night. A line is `L <time> <dBFS>` for 100 ms of sound, or `E <time> <event>`.
/// Times are seconds since 1970.
///
/// Everything happens on its own queue, so a slow or failing disk never holds up the caller. What
/// could not be written is kept and tried again.
///
/// `@unchecked Sendable`: all variables are touched only on `queue`.
final class NightFile: @unchecked Sendable {
    static let flushInterval = 5.0

    let queue = DispatchQueue(label: "night-file")
    let url: URL
    private let folder: URL
    private let onTrouble: @Sendable (Bool) -> Void
    private var pending = Data()
    private var handle: FileHandle?
    private var written: UInt64 = 0
    private var lastFlush = DispatchTime.now()
    private var isClosed = false

    /// Creates nothing yet. `onTrouble` is told after each attempt whether writing failed.
    init(folder: URL, start: Date, onTrouble: @escaping @Sendable (Bool) -> Void) {
        self.folder = folder
        let style = Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted)
        url = folder.appending(path: "night-\(start.formatted(style)).txt")
        self.onTrouble = onTrouble
    }

    func add(_ levels: [Level]) {
        queue.async { [self] in
            guard !isClosed else { return }
            for level in levels { append("L", level.start, Self.decimal(level.dBFS)) }
            if DispatchTime.now() >= lastFlush + Self.flushInterval { flush() }
        }
    }

    /// Writes an event at once, with everything before it.
    func add(_ event: String, at time: Date) {
        queue.async { [self] in
            guard !isClosed else { return }
            append("E", time, event)
            flush()
        }
    }

    /// Writes what is waiting, or tries again after a failure.
    func flushIfDue() {
        queue.async { [self] in
            if DispatchTime.now() >= lastFlush + Self.flushInterval { flush() }
        }
    }

    /// Takes nothing more, writes the rest and closes the file.
    func close() {
        queue.async { [self] in
            isClosed = true
            finish()
        }
    }

    private func finish() {
        flush()
        if pending.isEmpty {
            try? handle?.close()
            handle = nil
        } else {
            queue.asyncAfter(deadline: .now() + Self.flushInterval) { [self] in finish() }
        }
    }

    private func append(_ kind: String, _ time: Date, _ text: String) {
        pending.append(Data("\(kind) \(Self.decimal(time.timeIntervalSince1970)) \(text)\n".utf8))
    }

    private func flush() {
        lastFlush = .now()
        guard !pending.isEmpty else { return }
        do {
            let file = try handle ?? open()
            handle = file
            // A write that failed halfway may have left a piece behind.
            try file.truncate(atOffset: written)
            try file.write(contentsOf: pending)
            try file.synchronize()
            written += UInt64(pending.count)
            pending.removeAll()
            onTrouble(false)
        } catch {
            try? handle?.close()
            handle = nil
            onTrouble(true)
        }
    }

    /// The folder leaves backups before the first file is in it. File protection stays the default.
    private func open() throws -> FileHandle {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var excluded = folder
        try excluded.setResourceValues(values)
        if !files.fileExists(atPath: url.path) {
            written = 0
            try Data().write(to: url, options: .withoutOverwriting)
        }
        return try FileHandle(forUpdating: url)
    }

    private static func decimal(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
