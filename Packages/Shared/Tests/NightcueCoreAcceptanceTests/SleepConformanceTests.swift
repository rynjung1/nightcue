import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 5c: the suites for SleepSignalSource and SleepHistoryProvider must pass the fakes and catch each planted
// fault.

// MARK: Sleep estimates

private enum SignalFault: CaseIterable {
    case none, neverAnswers, isMoreThanCertain, hasANegativeChance, hasANaNChance,
        putsOnsetInTheFuture

    var rule: String? {
        switch self {
        case .none: nil
        case .neverAnswers: "signal.answers"
        case .isMoreThanCertain, .hasANegativeChance, .hasANaNChance: "signal.pDeep"
        case .putsOnsetInTheFuture: "signal.onset"
        }
    }

    /// Finds onset 20 minutes after the first sample. Without a fault it is a correct source.
    func source() -> FakeSleepSignalSource {
        let first = FirstTime()
        return FakeSleepSignalSource { sample in
            if self == .neverAnswers { return nil }
            let onset = first.of(sample.time) + 1_200
            let isKnown = sample.time >= onset || self == .putsOnsetInTheFuture
            let chance: Double =
                switch self {
                case .isMoreThanCertain: 1.1
                case .hasANegativeChance: -0.1
                case .hasANaNChance: .nan
                default: isKnown ? 1 : 0
                }
            return SleepEstimate(
                time: sample.time, sleepOnset: isKnown ? onset : nil, pDeep: chance,
                stirring: false, signalOK: true)
        }
    }
}

/// Remembers the first time it is given. The lock guards it.
private final class FirstTime: @unchecked Sendable {
    private let lock = NSLock()
    private var first: Date?
    func of(_ time: Date) -> Date {
        lock.withLock {
            let value = first ?? time
            first = value
            return value
        }
    }
}

@Test(.timeLimit(.minutes(1)), arguments: SignalFault.allCases)
private func signalSuiteJudges(_ fault: SignalFault) async {
    let found = await SleepSignalSourceConformance.run { fault.source() }
    if let rule = fault.rule {
        #expect(found.map(\.rule).contains(rule), "\(fault): \(found)")
    } else {
        #expect(found == [])
    }
}

// MARK: Sleep history

@Test func theFakePassesTheHistorySuite() async {
    let found = await SleepHistoryProviderConformance.run { FakeSleepHistoryProvider(stages: $0) }
    #expect(found == [])
}

private struct BrokenHistory: SleepHistoryProvider {
    enum Fault: CaseIterable {
        case cutsToTheRange, includesTouchingStages, dropsStagesThatBeganEarlier,
            dropsStagesThatEndLater
        case newestFirst, throwsWhenEmpty, forgetsAwake

        var rule: String {
            switch self {
            case .cutsToTheRange: "history.uncut"
            case .includesTouchingStages, .dropsStagesThatBeganEarlier, .dropsStagesThatEndLater:
                "history.range"
            case .newestFirst: "history.order"
            case .throwsWhenEmpty: "history.empty"
            case .forgetsAwake: "history.stages"
            }
        }
    }

    struct NothingThere: Error {}
    let fault: Fault
    let all: [SleepStageInterval]

    func stages(from: Date, to: Date) async throws -> [SleepStageInterval] {
        if fault == .throwsWhenEmpty, all.isEmpty { throw NothingThere() }
        let found = all.sorted { $0.start < $1.start }.filter {
            switch fault {
            case .includesTouchingStages: $0.end >= from && $0.start <= to
            case .dropsStagesThatBeganEarlier: $0.start >= from && $0.start < to
            case .dropsStagesThatEndLater: $0.end > from && $0.end <= to
            case .forgetsAwake: $0.end > from && $0.start < to && $0.stage != .awake
            default: $0.end > from && $0.start < to
            }
        }
        switch fault {
        case .cutsToTheRange:
            return found.map {
                SleepStageInterval(
                    start: max($0.start, from), end: min($0.end, to), stage: $0.stage)
            }
        case .newestFirst: return found.reversed()
        default: return found
        }
    }
}

@Test(.timeLimit(.minutes(1)), arguments: BrokenHistory.Fault.allCases)
private func historySuiteCatches(_ fault: BrokenHistory.Fault) async {
    let found = await SleepHistoryProviderConformance.run { BrokenHistory(fault: fault, all: $0) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}
