#if DEBUG

import Foundation
import NightcueCore

/// A contract rule that an implementation broke, as found by a conformance suite.
public struct Violation: Equatable, Sendable, CustomStringConvertible {
    /// The rule's name, for example "engine.clamp".
    public var rule: String
    /// What was expected and what happened.
    public var detail: String

    /// Creates a violation from its parts.
    public init(rule: String, detail: String) {
        self.rule = rule
        self.detail = detail
    }

    /// The rule and the detail on one line.
    public var description: String { "\(rule): \(detail)" }
}

/// Ends the current group of checks. Whatever caused it has already been reported.
struct GroupStopped: Error {}

private struct TimedOut: Error {}

/// Where the audio suites get their time: how late it is, and how to wait.
///
/// Suites for real code use the real time. The suites' own tests can set the time instead, for the suite
/// and the fakes together, so that a slow machine can't change the result.
struct SuiteTime: Sendable {
    var now: @Sendable () -> ContinuousClock.Instant
    var wait: @Sendable (Duration) async -> Void

    static let real = SuiteTime(now: { .now }, wait: { try? await Task.sleep(for: $0) })
}

/// Collects violations, and runs every call to the code under test with a time limit.
final class Report: Sendable {
    /// How long one call, or one wait for a stream, may take. If the whole process stands still, that
    /// counts as one ``tick`` at most.
    static let timeLimit: TimeInterval = 3
    /// How long one call to a store may take. A store may itself keep trying for some seconds, and other tests in the
    /// process can hold it up. The limit is only there to end a hang.
    static let storeTimeLimit: TimeInterval = 30
    /// How long making a new subject may take. The first audio session or database is slow, and a busy test
    /// machine can stand still for a while. The limit is only there to end a hang.
    static let makeTimeLimit: TimeInterval = 60
    /// How long a cue controller may take for one made-up night, which is thousands of calls.
    static let nightTimeLimit: TimeInterval = 10
    /// The step in which time limits are counted.
    static let tick: TimeInterval = 0.1
    /// How far apart two levels may be and still count as equal, in decibels. Real engines convert
    /// to linear gain and back.
    static let tolerance = 0.01

    private let found = Locked<[Violation]>([])
    private let callLimit: TimeInterval
    private let endsAtTimeout: Bool
    private let hasTimedOut = Locked(false)

    /// - Parameters:
    ///   - callLimit: How long one call may take, unless it gets a limit of its own.
    ///   - endsAtTimeout: Whether the groups after a call that took too long are left out. With a long limit, code that
    ///     never answers would otherwise take minutes.
    init(callLimit: TimeInterval = timeLimit, endsAtTimeout: Bool = false) {
        self.callLimit = callLimit
        self.endsAtTimeout = endsAtTimeout
    }

    /// For a suite that checks a store.
    static func forStore() -> Report { Report(callLimit: storeTimeLimit, endsAtTimeout: true) }

    var violations: [Violation] { found.withLock { $0 } }

    func fail(_ rule: String, _ detail: String) {
        found.withLock { $0.append(Violation(rule: rule, detail: detail)) }
    }

    /// Runs one group of checks on a fresh subject. `rule` is reported if it can't be made.
    func group<Subject: Sendable>(
        _ rule: String, _ make: @escaping @Sendable () async throws -> Subject,
        _ body: (Subject) async throws -> Void
    ) async {
        if endsAtTimeout, hasTimedOut.withLock({ $0 }) { return }
        do {
            try await body(
                try await run(
                    rule, "making the implementation to test", limit: Self.makeTimeLimit, make))
        } catch is GroupStopped {
        } catch {
            fail(rule, "unexpected error: \(error)")
        }
    }

    /// Runs a call that must succeed. If it throws or takes too long, reports `rule` and ends the
    /// group, because later checks would build on it.
    @discardableResult
    func run<Value: Sendable>(
        _ rule: String, _ what: String, limit: TimeInterval? = nil,
        _ call: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let limit = limit ?? callLimit
        do {
            return try await limited(limit, call)
        } catch is TimedOut {
            hasTimedOut.withLock { $0 = true }
            fail(rule, "\(what): expected it to finish, but it took over \(limit) s")
        } catch {
            fail(rule, "\(what): expected success, but it threw \(error)")
        }
        throw GroupStopped()
    }

    /// Runs a call that must throw `expected`.
    func refuse<Failure: Error & Equatable, Value: Sendable>(
        _ rule: String, _ what: String, _ expected: Failure,
        _ call: @escaping @Sendable () async throws -> Value
    ) async throws {
        do {
            let value = try await limited(callLimit, call)
            fail(rule, "\(what): expected it to throw \(expected), but it returned \(value)")
        } catch is TimedOut {
            hasTimedOut.withLock { $0 = true }
            fail(rule, "\(what): expected \(expected), but it took over \(callLimit) s")
            throw GroupStopped()
        } catch {
            if error as? Failure != expected {
                fail(rule, "\(what): expected it to throw \(expected), but it threw \(error)")
            }
        }
    }

    func expect(_ rule: String, _ what: String, _ holds: Bool, _ expected: String, got: Any) {
        if !holds { fail(rule, "\(what): expected \(expected), but got \(got)") }
    }

    func expectEqual<Value: Equatable>(
        _ rule: String, _ what: String, _ got: Value, _ expected: Value
    ) {
        expect(rule, what, got == expected, "\(expected)", got: got)
    }

    func expectLevel(_ rule: String, _ what: String, _ got: DBFS?, _ expected: Double) {
        // NaN is never within the tolerance, so it is reported.
        let isClose = got.map { abs($0.value - expected) <= Self.tolerance } ?? false
        expect(
            rule, what, isClose, "\(expected) dBFS",
            got: got.map { "\($0.value) dBFS" } ?? "no sound")
    }

    /// Returns the result of `call`, or throws `TimedOut`. At the limit the call is cancelled and
    /// left behind, so one that ignores cancellation, or blocks its thread, can't hang the suite.
    ///
    /// The limit is counted in ticks. After a time in which the whole process stood still, as on an
    /// overloaded machine, Dispatch delivers the missed ticks as one, so the call isn't blamed for it.
    ///
    /// The result travels through the lock, not the continuation. Both are safe, but the thread
    /// sanitizer reports a false data race on values that a continuation hands over.
    private func limited<Value: Sendable>(
        _ limit: TimeInterval, _ call: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let outcome = Locked<Result<Value, any Error>?>(nil)
        let timer = DispatchSource.makeTimerSource(queue: Self.timers)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            // The first result wins and resumes the continuation; a later one is dropped.
            let settle: @Sendable (Result<Value, any Error>) -> Void = { result in
                let isFirst = outcome.withLock { held in
                    guard held == nil else { return false }
                    held = result
                    return true
                }
                if isFirst { continuation.resume() }
            }
            let work = Task(executorPreference: OwnThreadExecutor.shared) {
                do {
                    settle(.success(try await call()))
                } catch {
                    settle(.failure(error))
                }
            }
            let ticksLeft = Locked(Int((limit / Self.tick).rounded(.up)))
            timer.setEventHandler {
                let isOver = ticksLeft.withLock {
                    $0 -= 1
                    return $0 <= 0
                }
                guard isOver else { return }
                settle(.failure(TimedOut()))
                work.cancel()
            }
            timer.schedule(deadline: .now() + Self.tick, repeating: Self.tick)
            timer.activate()
        }
        timer.cancel()
        guard let result = outcome.withLock({ $0 }) else { throw TimedOut() }
        return try result.get()
    }

    private static let timers = DispatchQueue(label: "nightcue.conformance.timers")
}

/// Runs each job on a thread that Dispatch provides for it alone.
///
/// Swift's own pool has one thread per core. Code under test that blocks its thread would use them up
/// and stop every other task in the process, including the one that reports the timeout. A new
/// serial queue always gets a thread, up to the system's limit of several hundred. The code under
/// test inherits this executor, except in detached tasks that it makes itself.
private final class OwnThreadExecutor: TaskExecutor {
    static let shared = OwnThreadExecutor()

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        DispatchQueue(label: "nightcue.conformance.call").async {
            job.runSynchronously(on: self.asUnownedTaskExecutor())
        }
    }
}

#endif
