import Foundation
import Synchronization

/// Which process this code runs in.
public enum ProcessKind: String, Codable, Sendable {
    case app, widgetExtension, unknown

    public static let current: Self =
        switch Bundle.main.bundleURL.pathExtension {
        case "app": .app
        case "appex": .widgetExtension
        default: .unknown
        }
}

public enum AppInit: String, Codable, Sendable {
    case finished, notFinished
    /// The extension has no `App`.
    case none
}

/// As far as the process can tell.
public enum Lock: String, Codable, Sendable {
    /// Protected files are closed, so the phone is locked.
    case locked
    /// Protected files are open: unlocked, or locked only moments ago, or without a passcode.
    case open
    case cannotTell
}

/// What was true when an action began.
public struct Surroundings: Codable, Equatable, Sendable {
    public var process: ProcessKind
    public var appInit: AppInit
    public var lock: Lock
    /// Whether this was the first action of its process.
    public var isFirst: Bool
    /// How long after the app's `init`. An action that comes much later found the app running, also if
    /// it was the first.
    public var secondsSinceInit: Double?

    private struct Ready {
        let time: ContinuousClock.Instant
        let areFilesOpen: @MainActor @Sendable () -> Bool
    }
    private static let ready = Mutex<Ready?>(nil)
    private static let hasRun = Mutex(false)

    init(
        process: ProcessKind, appInit: AppInit, lock: Lock, isFirst: Bool,
        secondsSinceInit: Double? = nil
    ) {
        self.process = process
        self.appInit = appInit
        self.lock = lock
        self.isFirst = isFirst
        self.secondsSinceInit = secondsSinceInit
    }

    /// Whether the app was started for this action. It says no if someone opened the app before.
    var startedTheApp: Bool { isFirst && (secondsSinceInit ?? 0) < 5 }

    /// The last line of the app's `init`.
    ///
    /// - Parameter areFilesOpen: Asks the app whether protected files can be read. An extension can't
    ///   ask that.
    public static func appInitFinished(areFilesOpen: @escaping @MainActor @Sendable () -> Bool) {
        ready.withLock { $0 = Ready(time: .now, areFilesOpen: areFilesOpen) }
    }

    static func now() async -> Self {
        let isFirst = hasRun.withLock { hasRun in
            defer { hasRun = true }
            return !hasRun
        }
        let ready = ready.withLock { $0 }
        let process = ProcessKind.current
        let appInit: AppInit =
            if process != .app { .none } else { ready == nil ? .notFinished : .finished }
        guard let ready else {
            return Self(process: process, appInit: appInit, lock: .cannotTell, isFirst: isFirst)
        }
        let seconds = (ContinuousClock.now - ready.time) / .seconds(1)
        return Self(
            process: process, appInit: appInit, lock: await ready.areFilesOpen() ? .open : .locked,
            isFirst: isFirst, secondsSinceInit: seconds)
    }
}
