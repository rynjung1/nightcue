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

    private static let areFilesOpen = Mutex<(@MainActor @Sendable () -> Bool)?>(nil)

    /// The last line of the app's `init`.
    ///
    /// - Parameter areFilesOpen: Asks the app whether protected files can be read. An extension can't
    ///   ask that.
    public static func appInitFinished(areFilesOpen: @escaping @MainActor @Sendable () -> Bool) {
        self.areFilesOpen.withLock { $0 = areFilesOpen }
    }

    static func now() async -> Self {
        let ask = areFilesOpen.withLock { $0 }
        let process = ProcessKind.current
        let appInit: AppInit =
            if process != .app { .none } else { ask == nil ? .notFinished : .finished }
        guard let ask else { return Self(process: process, appInit: appInit, lock: .cannotTell) }
        return Self(process: process, appInit: appInit, lock: await ask() ? .open : .locked)
    }
}
