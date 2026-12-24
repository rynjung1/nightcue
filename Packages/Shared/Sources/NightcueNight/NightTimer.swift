/// Waits for the end of a night, and for the next try to save one.
struct NightTimer: Sendable {
    /// Nil for the continuous clock, which also runs while the phone sleeps.
    let wait: (@Sendable (Duration) async throws -> Void)?

    /// Returns after that time, and throws if the task is cancelled.
    func sleep(for duration: Duration) async throws {
        if let wait {
            try await wait(duration)
        } else {
            try await Task.sleep(for: duration, clock: .continuous)
        }
    }
}
