#if DEBUG

import Foundation
import NightcueCore

/// A ``SleepSignalSource`` that plays back a script or answers each microphone sample.
public struct FakeSleepSignalSource: SleepSignalSource {
    private enum Mode: Sendable {
        case script([SleepEstimate])
        case respond(@Sendable (MicLevelSample) -> SleepEstimate?)
    }

    private let mode: Mode

    /// Creates a source that returns `script` at once and then finishes, ignoring the microphone.
    public init(script: [SleepEstimate]) {
        mode = .script(script)
    }

    /// Creates a source that calls `respond` for each sample and passes on what it returns, if
    /// anything. It finishes when the microphone stream does.
    public init(respond: @escaping @Sendable (MicLevelSample) -> SleepEstimate?) {
        mode = .respond(respond)
    }

    /// Returns the scripted estimates, or one for each sample that gets an answer.
    public func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<
        SleepEstimate
    > {
        AsyncStream { continuation in
            switch mode {
            case .script(let script):
                for estimate in script { continuation.yield(estimate) }
                continuation.finish()
            case .respond(let respond):
                let task = Task {
                    for await sample in mic {
                        if let estimate = respond(sample) { continuation.yield(estimate) }
                    }
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }
}

/// A ``SleepHistoryProvider`` with a fixed set of sleep stages.
public final class FakeSleepHistoryProvider: SleepHistoryProvider {
    /// A call the provider received.
    public enum Call: Equatable, Sendable {
        /// A call to `stages`.
        case stages(from: Date, to: Date)
    }

    private let stages: [SleepStageInterval]
    private let log = Locked(CallLog<Call>())

    /// Creates a provider that holds `stages`, in any order. Leave empty for a user with no tracker.
    public init(stages: [SleepStageInterval] = []) {
        self.stages = stages.sorted { $0.start < $1.start }
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { log.withLock { $0.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    public func failNext(with error: any Error) {
        log.withLock { $0.failNext(with: error) }
    }

    /// Returns the stages that overlap the range, uncut and oldest first.
    public func stages(from: Date, to: Date) async throws -> [SleepStageInterval] {
        try log.withLock { try $0.recordThrowing(.stages(from: from, to: to)) }
        return stages.filter { $0.end > from && $0.start < to }
    }
}

#endif
