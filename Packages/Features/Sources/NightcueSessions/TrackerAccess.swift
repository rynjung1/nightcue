/// The only way from an action in Shortcuts to the app's tracker.
///
/// iOS can run an action before the app has opened its stores. So the app registers how to get the
/// tracker, not the tracker: in the `init` of the app, before anything else can wait, with
/// `AppDependencyManager.shared.add(dependency:)`. Without it an action can't run at all.
///
/// The actions run one after the other, in the order in which they came, also while the stores are
/// opening: else a stop could overtake the start before it, and the loop would play on without the
/// study app. That holds for one access and its copies. So make one, keep it in a constant and
/// register that, as `add(dependency:)` may ask for its argument again for each action.
public struct TrackerAccess: Sendable {
    private let tracker: @Sendable () async throws -> SessionTracker
    private let turns = Turns()

    /// Creates an access.
    ///
    /// - Parameter tracker: Gives the one tracker of the app, and opens the stores first if need be.
    ///   It is asked once for each run of an action, as the app may have another tracker after
    ///   everything was deleted.
    public init(_ tracker: @escaping @Sendable () async throws -> SessionTracker) {
        self.tracker = tracker
    }

    /// One run, in its turn: from asking for the tracker to the end of the call. It goes on if iOS
    /// gives up on the action, and nothing keeps the tracker after it.
    func run(_ call: @escaping @Sendable (SessionTracker) async throws -> Void) async throws {
        try await turns.run { [tracker] in try await call(tracker()) }
    }
}
