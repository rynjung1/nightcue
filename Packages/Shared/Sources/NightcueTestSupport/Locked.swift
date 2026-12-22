#if DEBUG

import Foundation

/// A value that only one task at a time can touch.
///
/// `@unchecked Sendable` is safe here because `value` is private and every access goes through
/// `lock`. The fakes hold all their mutable state in one of these, so none needs its own exception.
final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) {
        self.value = value
    }

    /// Runs `body` with exclusive access. Don't call back into the same fake from `body`.
    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

/// The calls a fake has received, and the errors it has been told to throw.
struct CallLog<Call: Sendable>: Sendable {
    private(set) var calls: [Call] = []
    private var failures: [any Error] = []

    mutating func failNext(with error: any Error) {
        failures.append(error)
    }

    /// Records a call that can't throw.
    mutating func record(_ call: Call) {
        calls.append(call)
    }

    /// Records a call, then throws the next scripted error, if there is one.
    mutating func recordThrowing(_ call: Call) throws {
        calls.append(call)
        if !failures.isEmpty { throw failures.removeFirst() }
    }
}

#endif
