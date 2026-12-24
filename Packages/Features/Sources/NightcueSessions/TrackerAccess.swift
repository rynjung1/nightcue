/// The only way from an action in Shortcuts to the app's tracker.
///
/// iOS can run an action before the app has opened its stores. So the app registers how to get the
/// tracker, not the tracker: in the `init` of the app, before anything else can wait, with
/// `AppDependencyManager.shared.add(dependency:)`. Without it an action can't run at all.
public struct TrackerAccess: Sendable {
    private let tracker: @Sendable () async throws -> SessionTracker

    /// Creates an access.
    ///
    /// - Parameter tracker: Gives the one tracker of the app, and opens the stores first if need be.
    ///   It is asked once for each run of an action, as the app may have another tracker after
    ///   everything was deleted.
    public init(_ tracker: @escaping @Sendable () async throws -> SessionTracker) {
        self.tracker = tracker
    }

    /// The tracker to use for one run. Don't keep it.
    func current() async throws -> SessionTracker { try await tracker() }
}
