/// For a tracker whose test isn't about the watch: its check by itself, every 15 real seconds, never
/// comes. On a slow machine it would come in the middle of a test.
@Sendable func untilCancelled(_ duration: Duration) async throws {
    while true { try await Task.sleep(for: .seconds(3600)) }
}
