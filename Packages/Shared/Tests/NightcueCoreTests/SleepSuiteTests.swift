import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// The manager's acceptance tests plant 12 faults in the sleep suites. These add cases they don't reach.

private struct OddSource: SleepSignalSource {
    enum Kind: CaseIterable {
        case answersRarelyAndNeverFinishes, answersOnATimer
        case staysSilentForGood, dividesByNoSamples, blocks, trustsSilenceOnceItHasHeard

        var rule: String? {
            switch self {
            case .answersRarelyAndNeverFinishes, .answersOnATimer: nil
            case .staysSilentForGood, .blocks: "signal.answers"
            case .dividesByNoSamples: "signal.pDeep"
            case .trustsSilenceOnceItHasHeard: "signal.silence"
            }
        }
    }

    let kind: Kind

    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
    {
        if kind == .blocks { DispatchSemaphore(value: 0).wait() }
        let (stream, output) = AsyncStream.makeStream(of: SleepEstimate.self)
        @Sendable func answer(_ time: Date, _ pDeep: Double, _ hears: Bool) {
            output.yield(
                SleepEstimate(
                    time: time, sleepOnset: nil, pDeep: pDeep, stirring: false, signalOK: hears))
        }
        let work = Task {
            var (count, calm, last) = (0.0, 0.0, lightsOut)
            var (hears, hasHeard) = (false, false)
            for await sample in mic {
                count += 1
                if sample.rms.value < -40 { calm += 1 }
                last = sample.time
                hears = sample.rms.value > -160
                hasHeard = hasHeard || hears
                // Every 10 s of samples.
                if kind == .trustsSilenceOnceItHasHeard,
                    count.truncatingRemainder(dividingBy: 100) == 0
                {
                    answer(sample.time, calm / count, hasHeard)
                }
                // Once every 20 minutes of samples.
                if kind == .answersRarelyAndNeverFinishes,
                    count.truncatingRemainder(dividingBy: 12_000) == 0
                {
                    answer(sample.time, calm / count, hears)
                }
            }
            switch kind {
            case .answersOnATimer:
                // Answers every second for as long as someone listens.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    answer(last, 0.5, hears)
                }
            case .dividesByNoSamples:
                answer(last, calm / count, hears)
                output.finish()
            default: break
            }
        }
        output.onTermination = { _ in work.cancel() }
        return stream
    }
}

@Test(.timeLimit(.minutes(1)), arguments: OddSource.Kind.allCases)
private func signalSuiteJudgesAlso(_ kind: OddSource.Kind) async {
    let found = await SleepSignalSourceConformance.run { OddSource(kind: kind) }
    if let rule = kind.rule {
        #expect(found.map(\.rule) == [rule], "\(found)")
    } else {
        #expect(found == [])
    }
}

private struct OddHistory: SleepHistoryProvider {
    enum Fault: CaseIterable {
        case repeatsAStage, makesUpAStage, throwsInAGap, mixesUpTheStages

        var rule: String {
            switch self {
            case .repeatsAStage, .makesUpAStage, .mixesUpTheStages: "history.range"
            case .throwsInAGap: "history.empty"
            }
        }
    }

    struct NothingThere: Error {}
    let fault: Fault
    let all: [SleepStageInterval]

    func stages(from: Date, to: Date) async throws -> [SleepStageInterval] {
        var found = all.filter { $0.end > from && $0.start < to }.sorted { $0.start < $1.start }
        if found.isEmpty, !all.isEmpty, fault == .throwsInAGap { throw NothingThere() }
        guard let last = found.last else { return found }
        switch fault {
        case .repeatsAStage: found.append(last)
        case .makesUpAStage:
            found.append(
                SleepStageInterval(start: last.end, end: last.end + 60, stage: last.stage))
        case .mixesUpTheStages:
            found = found.map {
                var stage = $0
                stage.stage = $0.stage == .deep ? .rem : $0.stage == .rem ? .deep : $0.stage
                return stage
            }
        case .throwsInAGap: break
        }
        return found
    }
}

@Test(arguments: OddHistory.Fault.allCases)
private func historySuiteCatchesAlso(_ fault: OddHistory.Fault) async {
    let found = await SleepHistoryProviderConformance.run { OddHistory(fault: fault, all: $0) }
    #expect(found.map(\.rule).contains(fault.rule), "\(found)")
}
