import Foundation
import NightcueCore
import NightcuePolicy

/// What the replay tool says about recorded nights.
///
/// What it says may be pasted into a log, and the nights may be real. So it never names a file, a
/// date, a clock time, a subject, a sound, a level, or the reason why a file couldn't be read.
public enum ReplayReport {
    /// Replays each file and returns the exit code: 0 if all were shown, 1 if any was not, 2 if there
    /// were none.
    ///
    /// - Parameters:
    ///   - paths: The files to show, in this order.
    ///   - read: Returns what a file holds, or nil if it can't be read.
    ///   - show: Takes text for standard output, without its last line break.
    ///   - complain: Takes a line for standard error, without its line break.
    public static func run(
        _ paths: [String], read: (String) -> Data?, show: (String) -> Void,
        complain: (String) -> Void
    ) -> Int32 {
        guard !paths.isEmpty else {
            complain("usage: replay <file>...")
            return 2
        }
        var code: Int32 = 0
        for (index, path) in paths.enumerated() {
            let title = "Night \(index + 1)"
            // The error is dropped here, because its text can quote the file.
            guard let data = read(path),
                let night = try? JSONDecoder().decode(RecordedNight.self, from: data)
            else {
                complain("\(title): not a recorded night")
                code = 1
                continue
            }
            show(([title] + lines(for: night)).joined(separator: "\n") + "\n")
        }
        return code
    }

    /// Replays one night and describes it in four lines: cues, stops, ceiling and deep sleep.
    static func lines(for night: RecordedNight) -> [String] {
        let result = ReplaySimulator.run(night)
        return [
            "cues: " + cues(result, in: night),
            "stops: " + stops(result),
            "ceiling: " + ceiling(result, in: night),
            "deep sleep: " + deepSleep(result),
        ]
    }

    private static func cues(_ result: ReplayResult, in night: RecordedNight) -> String {
        let firstEstimate = night.steps.lazy.compactMap { step -> Date? in
            if case .estimate(let estimate) = step { estimate.time } else { nil }
        }.first
        guard let firstEstimate, let first = result.cues.first, let last = result.cues.last else {
            return "0"
        }
        let (from, to) = (
            first.time.timeIntervalSince(firstEstimate) / 60,
            last.time.timeIntervalSince(firstEstimate) / 60
        )
        return "\(result.cues.count), from \(text(from, decimals: 1)) to "
            + "\(text(to, decimals: 1)) min after the first estimate"
    }

    /// Counts the stops by reason, in order of first appearance.
    private static func stops(_ result: ReplayResult) -> String {
        var counts: [(reason: StopReason, count: Int)] = []
        for stop in result.stops {
            if let known = counts.firstIndex(where: { $0.reason == stop.reason }) {
                counts[known].count += 1
            } else {
                counts.append((stop.reason, 1))
            }
        }
        guard !counts.isEmpty else { return "none" }
        return counts.map { "\($0.reason.rawValue) \($0.count)" }.joined(separator: ", ")
    }

    private static func ceiling(_ result: ReplayResult, in night: RecordedNight) -> String {
        // A plan's ceiling below silence counts as silence.
        let drop = max(night.plan.ceiling.value, -160) - result.finalCeiling.value
        return drop > 0 ? "lowered by \(text(drop, decimals: 1)) dB" : "not lowered"
    }

    private static func deepSleep(_ result: ReplayResult) -> String {
        guard let share = result.shareInDeepSleep else { return "unverified" }
        return "\(result.cuesInDeepSleep) of \(result.cuesWithKnownStage) cues with a known stage "
            + "(\(text(share * 100, decimals: 0))%)"
    }

    /// Writes a number with a point as the decimal sign, whatever the settings of the computer.
    private static func text(_ number: Double, decimals: Int) -> String {
        String(format: "%.\(decimals)f", locale: Locale(identifier: "en_US_POSIX"), number)
    }
}
