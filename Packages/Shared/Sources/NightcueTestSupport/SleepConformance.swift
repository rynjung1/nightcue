#if DEBUG

import Foundation
import NightcueCore

// MARK: Sleep estimates

/// Checks that a ``SleepSignalSource`` follows docs/CONTRACTS.md.
///
/// It feeds the source nights of made-up microphone samples, all at once instead of in real time, ends
/// the microphone stream, and checks every estimate. What the contract leaves open is not checked: how
/// often estimates come, how good they are, and whether the stream of estimates finishes.
///
/// Of `signalOK`, two things are checked:
/// - It is false from 30 s into a stretch of digital silence until that ends. No room is that quiet, but a
///   microphone without permission is.
/// - It is true at least once in a calm night, and at least once later than 5 minutes after the silence in a
///   restless one.
public enum SleepSignalSourceConformance {
    /// Returns every rule the source breaks; empty if it conforms. A rule is reported at most once per
    /// night.
    ///
    /// - Parameter make: Returns a new source each time it is called.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any SleepSignalSource
    ) async -> [Violation] {
        let report = Report()
        for night in MicNight.all {
            await report.group("signal.answers", make) { source in
                let (mic, input) = AsyncStream.makeStream(of: MicLevelSample.self)
                let stream = try await report.run(
                    "signal.answers", "asking for the estimates of \(night.name)"
                ) {
                    source.estimates(mic: mic, lightsOut: night.lightsOut)
                }
                // Far longer than the patience in `read`, which must be what ends a slow night.
                let estimates = try await report.run(
                    "signal.answers", "reading the estimates of \(night.name)", limit: 60
                ) {
                    for sample in night.samples { input.yield(sample) }
                    input.finish()
                    return await read(stream, of: night)
                }
                check(estimates, of: night, report)
            }
            // A source that can't be made, or never answers, would only do so again.
            if report.violations.contains(where: { $0.rule == "signal.answers" }) { break }
        }
        return report.violations
    }

    /// Returns the estimates that come before the stream finishes or goes quiet.
    private static func read(
        _ stream: AsyncStream<SleepEstimate>, of night: MicNight
    ) async -> [SleepEstimate] {
        let read = Locked((estimates: [SleepEstimate](), isFinished: false))
        let reader = Task {
            for await estimate in stream {
                read.withLock { $0.estimates.append(estimate) }
            }
            read.withLock { $0.isFinished = true }
        }
        // The source may work through the samples slowly, so its first answer may take longer. With no
        // samples, no answer is needed.
        let patience: Duration = night.samples.isEmpty ? .seconds(1) : .seconds(10)
        let clock = ContinuousClock()
        var (waited, quiet, count) = (Duration.zero, Duration.zero, 0)
        while waited < patience {
            let (now, isFinished) = read.withLock { ($0.estimates.count, $0.isFinished) }
            if now != count { (count, quiet) = (now, .zero) }
            if isFinished || count > 0 && quiet > .seconds(2) { break }
            let before = clock.now
            try? await Task.sleep(for: .milliseconds(10))
            // If the whole process stood still, the source did too, so that counts as one short step.
            let step = min(clock.now - before, .milliseconds(100))
            waited += step
            quiet += step
        }
        reader.cancel()
        return read.withLock { $0.estimates }
    }

    private static func check(
        _ estimates: [SleepEstimate], of night: MicNight, _ report: Report
    ) {
        if !night.samples.isEmpty {
            report.expect(
                "signal.answers", "the estimates of \(night.name)", !estimates.isEmpty,
                "at least one", got: "none")
        }
        func when(_ estimate: SleepEstimate) -> String {
            "\(night.name), \(estimate.time.timeIntervalSince(night.lightsOut)) s after lights out"
        }
        // Both are written so that NaN is reported.
        if let wrong = estimates.first(where: { !($0.pDeep >= 0 && $0.pDeep <= 1) }) {
            report.fail(
                "signal.pDeep", "\(when(wrong)): expected pDeep in 0...1, but got \(wrong.pDeep)")
        }
        if let from = night.isHeardFrom, !estimates.isEmpty {
            report.expect(
                "signal.hears", "signalOK in \(night.name) from \(from) s after lights out",
                estimates.contains { $0.signalOK && $0.time > night.lightsOut + from },
                "true at least once", got: "none")
        }
        if let wrong = estimates.first(where: { $0.signalOK && night.isSilent(at: $0.time) }) {
            report.fail(
                "signal.silence",
                "\(when(wrong)): expected signalOK to be false in digital silence, but got true")
        } else if night.isOnlySilence,
            let wrong = estimates.first(where: { $0.sleepOnset != nil })
        {
            report.fail(
                "signal.silence",
                "\(when(wrong)): expected no sleepOnset in a night of only silence")
        }
        for estimate in estimates {
            guard let onset = estimate.sleepOnset else { continue }
            let ahead = onset.timeIntervalSince(estimate.time)
            if !(ahead <= 1e-6) {
                report.fail(
                    "signal.onset",
                    "\(when(estimate)): expected nil or an onset by then, but got one \(ahead) s later"
                )
                return
            }
        }
    }
}

/// What the microphone hears in one night.
private struct MicNight: Sendable {
    let name: String
    let samples: [MicLevelSample]
    /// From how many seconds after lights out a source must trust its signal at least once; nil if it need
    /// not.
    let isHeardFrom: TimeInterval?
    let lightsOut = nightStart
    /// The first and last moment of each stretch of digital silence. One that lasts to the last sample never
    /// ends.
    private let silences: [ClosedRange<Date>]

    init(name: String, samples: [MicLevelSample], isHeardFrom: TimeInterval? = nil) {
        self.name = name
        self.samples = samples
        self.isHeardFrom = isHeardFrom
        let isSilent = { (sample: MicLevelSample) in sample.rms.value <= -160 }
        var silences: [ClosedRange<Date>] = []
        var rest = samples[...]
        while let first = rest.firstIndex(where: isSilent) {
            let end = rest[first...].firstIndex { !isSilent($0) }
            let last = end.map { samples[$0 - 1].time } ?? .distantFuture
            silences.append(samples[first].time...last)
            rest = rest[(end ?? rest.endIndex)...]
        }
        self.silences = silences
    }

    /// Whether it had been digitally silent for at least 30 s by then, and still was.
    func isSilent(at time: Date) -> Bool {
        silences.contains { $0.contains(time) && time.timeIntervalSince($0.lowerBound) >= 30 }
    }

    /// Whether no sample held any sound.
    var isOnlySilence: Bool {
        !samples.isEmpty && samples.allSatisfy { $0.rms.value <= -160 }
    }

    static let all = [
        MicNight(name: "a calm night", samples: samples { _ in level(-52) }, isHeardFrom: 0),
        // Turning over every 7 minutes, a minute of digital silence, a cue now and then, and a gap.
        MicNight(
            name: "a restless night",
            samples: samples { second in
                switch second {
                case 1_500..<1_515: nil
                case 1_800..<1_860: level(-160)
                case _ where second.truncatingRemainder(dividingBy: 420) < 4: level(-18)
                default: level(-52)
                }
            },
            // 5 minutes after the silence.
            isHeardFrom: 2_160),
        // As when the microphone is forbidden: iOS then delivers silence, not an error.
        MicNight(name: "a night of only digital silence", samples: samples { _ in level(-160) }),
        MicNight(name: "a night without samples", samples: []),
    ]

    /// Returns 45 minutes of samples, one per 100 ms, with a little noise on each level.
    private static func samples(_ level: (Double) -> DBFS?) -> [MicLevelSample] {
        (0..<27_000).compactMap { index in
            let second = Double(index) / 10
            guard var rms = level(second) else { return nil }
            if rms.value > -160 { rms.value += Double(index * 7 % 5) / 4 }
            return MicLevelSample(
                time: nightStart + second, rms: rms, cuePlaying: index % 300 < 20 && second > 1_200)
        }
    }
}

private let nightStart = Date(timeIntervalSince1970: 1_700_000_000.25)
private func level(_ value: Double) -> DBFS { DBFS(value: value) }

// MARK: Sleep history

/// Checks that a ``SleepHistoryProvider`` follows docs/CONTRACTS.md.
///
/// The stages it uses never overlap or start together, because the contract doesn't say how to order
/// those.
public enum SleepHistoryProviderConformance {
    /// Returns every rule the provider breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new provider that holds the stages it is given, which are in no
    ///   particular order.
    public static func run(
        _ make: @escaping @Sendable ([SleepStageInterval]) async throws -> any SleepHistoryProvider
    ) async -> [Violation] {
        let report = Report()
        await report.group("history.empty", { try await make([]) }) { provider in
            try await expectNone(from: provider, "with no stages at all", 0, 600, report)
        }
        await report.group("history.empty", { try await make(recorded) }) { provider in
            try await expectNone(from: provider, "in a gap between stages", 125, 135, report)
            try await expectNone(from: provider, "long before the first stage", -600, -500, report)
        }
        await report.group("history.range", { try await make(recorded) }) { provider in
            for (what, from, to) in [
                ("the whole night", -60.0, 600.0),
                ("a range that touches the stages before and after", 40, 80),
                ("a range that begins and ends inside stages", 50, 145),
                ("a range inside one stage", 55, 60),
            ] {
                let found = try await ask(provider, "history.range", what, from, to, report)
                check(found, what, from, to, report)
                if what == "the whole night" {
                    let missing = Set(recorded.map(\.stage)).subtracting(found.map(\.stage))
                    report.expect(
                        "history.stages", "kinds of stage missing from \(what)", missing.isEmpty,
                        "none", got: missing.map(\.rawValue).sorted())
                }
            }
        }
        return report.violations
    }

    /// Asks for a range, in minutes after the night began.
    private static func ask(
        _ provider: any SleepHistoryProvider, _ rule: String, _ what: String, _ from: Double,
        _ to: Double, _ report: Report
    ) async throws -> [SleepStageInterval] {
        try await report.run(rule, "stages in \(what)") {
            try await provider.stages(from: nightStart + from * 60, to: nightStart + to * 60)
        }
    }

    private static func expectNone(
        from provider: any SleepHistoryProvider, _ what: String, _ from: Double, _ to: Double,
        _ report: Report
    ) async throws {
        let rule = "history.empty"
        let found = try await ask(provider, rule, "a range \(what)", from, to, report)
        report.expect(rule, "stages \(what)", found.isEmpty, "none", got: found.map(describe))
    }

    private static func check(
        _ found: [SleepStageInterval], _ what: String, _ from: Double, _ to: Double,
        _ report: Report
    ) {
        // Which recorded stage each one came from; nil if it lies inside none of its kind.
        let origins = found.map { stage in
            recorded.first {
                $0.stage == stage.stage && $0.start <= stage.start && stage.end <= $0.end
            }
        }
        for (stage, origin) in zip(found, origins) {
            guard let origin else { continue }
            report.expect(
                "history.uncut", "a stage in \(what)",
                origin.start == stage.start && origin.end == stage.end, describe(origin),
                got: describe(stage))
        }
        let (start, end) = (nightStart + from * 60, nightStart + to * 60)
        let expected = recorded.filter { $0.end > start && $0.start < end }.map(describe).sorted()
        let got = zip(found, origins).map { describe($1 ?? $0) }.sorted()
        report.expectEqual("history.range", "the stages in \(what)", got, expected)
        let starts = found.map(\.start)
        report.expect(
            "history.order", "the stages in \(what)", starts == starts.sorted(), "the oldest first",
            got: found.map(describe))
    }

    private static func describe(_ stage: SleepStageInterval) -> String {
        let (from, to) = (
            stage.start.timeIntervalSince(nightStart) / 60,
            stage.end.timeIntervalSince(nightStart) / 60
        )
        return "\(stage.stage.rawValue) from minute \(from) to \(to)"
    }

    /// Every kind of stage, out of order, with a gap from minute 120 to 140.
    private static let recorded = [
        (80.0, 100.0, SleepStage.rem), (0, 10, .awake), (140, 180, .core), (40, 80, .deep),
        (100, 120, .unknown), (180, 185, .awake), (10, 40, .core),
    ].map { SleepStageInterval(start: nightStart + $0 * 60, end: nightStart + $1 * 60, stage: $2) }
}

#endif
