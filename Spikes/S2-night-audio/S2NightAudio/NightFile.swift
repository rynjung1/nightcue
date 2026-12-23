import Foundation

/// One file for each night. A line is `L,<time>,<dBFS>` for 100 ms of sound, or `E,<time>,<event>`.
/// Times are seconds since 1970. The name ends in `.csv`, which `check-privacy.sh` refuses to commit.
///
/// Everything happens on its own queue, so a slow or failing disk never holds up the caller. What
/// could not be written is kept and tried again.
///
/// `@unchecked Sendable`: all variables are touched only on `queue`.
final class NightFile: @unchecked Sendable {
    static let flushInterval = 5.0

    let queue = DispatchQueue(label: "night-file")
    /// Different for every night, also for two that start in the same second.
    let url: URL
    private let folder: URL
    private let flushInterval: Double
    private let onTrouble: @Sendable (Bool) -> Void
    private var pending = Data()
    private var handle: FileHandle?
    private var written: UInt64 = 0
    private var lastFlush = DispatchTime.now()
    private var isCreated = false
    private var isClosed = false

    /// Creates nothing yet. `onTrouble` is told after each attempt whether writing failed.
    init(
        folder: URL, start: Date, flushInterval: Double = NightFile.flushInterval,
        onTrouble: @escaping @Sendable (Bool) -> Void
    ) {
        self.folder = folder
        self.flushInterval = flushInterval
        let style = Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted)
        url = folder.appending(path: "night-\(start.formatted(style))-\(UUID()).csv")
        self.onTrouble = onTrouble
    }

    func add(_ levels: [Level]) {
        queue.async { [self] in
            guard !isClosed else { return }
            for level in levels { append("L", level.start, Self.decimal(level.dBFS)) }
            if DispatchTime.now() >= lastFlush + flushInterval { flush() }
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
            if DispatchTime.now() >= lastFlush + flushInterval { flush() }
        }
    }

    /// Takes nothing more, writes the rest, trying as often as it takes, and closes the file. Then
    /// calls `done` on the file's queue.
    func close(done: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            isClosed = true
            finish(done: done)
        }
    }

    private func finish(done: @escaping @Sendable () -> Void) {
        flush()
        if pending.isEmpty {
            try? handle?.close()
            handle = nil
            done()
        } else {
            queue.asyncAfter(deadline: .now() + flushInterval) { [self] in finish(done: done) }
        }
    }

    private func append(_ kind: String, _ time: Date, _ text: String) {
        pending.append(Data("\(kind),\(Self.decimal(time.timeIntervalSince1970)),\(text)\n".utf8))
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
        // A file that this night didn't make is never written to: creating it then fails.
        if !isCreated || !files.fileExists(atPath: url.path) {
            try Data().write(to: url, options: .withoutOverwriting)
            isCreated = true
            written = 0
        }
        return try FileHandle(forUpdating: url)
    }

    private static func decimal(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
