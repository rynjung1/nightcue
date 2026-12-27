import Synchronization
import UIKit

/// Asks iOS for time to save the end of a night, as it may stop the app once the sound is off. iOS ends an app that
/// doesn't give that time back, so every request is ended exactly once, at the latest when its time runs out.
struct ExtraTime: Sendable {
    /// Asks for time, and returns the number of the request; nil if iOS refuses. iOS calls `expired` when the time runs
    /// out.
    let begin: @Sendable (_ expired: @escaping @Sendable () -> Void) -> Int?
    /// Ends the request with this number.
    let end: @Sendable (Int) -> Void

    init(
        begin: @escaping @Sendable (_ expired: @escaping @Sendable () -> Void) -> Int?,
        end: @escaping @Sendable (Int) -> Void
    ) {
        self.begin = begin
        self.end = end
    }

    /// Asks the app's own `UIApplication`. Make it once; after that every thread may use it.
    @MainActor init(_ application: UIApplication) {
        // Both calls are marked as callable from any thread in UIApplication.h (SDK of Xcode 26.6).
        self.init(
            begin: { expired in
                // The name shows up in the system's logs, so it says nothing about the night.
                let id = application.beginBackgroundTask(withName: "Save") { expired() }
                return id == .invalid ? nil : id.rawValue
            },
            end: { application.endBackgroundTask(UIBackgroundTaskIdentifier(rawValue: $0)) })
    }

    /// Asks for time, and returns what gives it back. That may be called more than once, and from any thread. Returns
    /// at once, as the sound is still on.
    func ask() -> @Sendable () -> Void {
        let request = Request(end: end)
        request.start(begin { request.finish() })
        return { request.finish() }
    }
}

/// One request. The end of the save and iOS can both finish it, also at the same moment.
private final class Request: Sendable {
    private struct State {
        /// Nil until iOS has answered, and if it refused.
        var id: Int?
        var isOver = false
    }
    private let state = Mutex(State())
    private let end: @Sendable (Int) -> Void

    init(end: @escaping @Sendable (Int) -> Void) { self.end = end }

    /// Takes the answer of iOS.
    func start(_ id: Int?) {
        let isOver = state.withLock {
            $0.id = id
            return $0.isOver
        }
        // The time ran out before the number was known.
        if isOver, let id { end(id) }
    }

    /// Ends the request, unless that has happened already.
    func finish() {
        let id = state.withLock { state -> Int? in
            guard !state.isOver else { return nil }
            state.isOver = true
            return state.id
        }
        if let id { end(id) }
    }
}
