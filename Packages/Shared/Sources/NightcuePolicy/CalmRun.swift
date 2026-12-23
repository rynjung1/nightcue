import Foundation
import NightcueCore

/// The unbroken run of usable sleep estimates up to now, and how deep the last 4 minutes were.
///
/// A single high estimate proves little, so nothing may play until the run is 4 minutes long. The run
/// starts again after a lost signal, an impossible `pDeep`, a long gap, or a time that goes back.
struct CalmRun: Sendable {
    /// How long the average looks back, and how long a run must be, in seconds.
    private static let span: TimeInterval = 240
    /// The longest time without an estimate that doesn't break the run, in seconds.
    private static let longestGap: TimeInterval = 60
    private static let lowestAverage = 0.9
    private static let lowestLatest = 0.85
    /// Lets a steady 0.9 pass, whose average can round to just below it.
    private static let rounding = 1e-9

    private var start: Date?
    /// The estimates of the last 4 minutes, oldest first, one for each time.
    private var recent: [(time: Date, pDeep: Double)] = []

    /// Adds an estimate, after starting again if it doesn't follow on from the last one. One with the
    /// same time as the last replaces it, so that each moment counts once.
    mutating func add(_ estimate: SleepEstimate) {
        guard estimate.signalOK, (0...1).contains(estimate.pDeep) else {
            self = CalmRun()
            return
        }
        // Written so that a time that is not a number breaks the run.
        if let last = recent.last,
            !(0...Self.longestGap).contains(estimate.time.timeIntervalSince(last.time))
        {
            self = CalmRun()
        }
        if start == nil { start = estimate.time }
        if recent.last?.time == estimate.time { recent.removeLast() }
        recent.append((estimate.time, estimate.pDeep))
        recent.removeAll { estimate.time.timeIntervalSince($0.time) >= Self.span }
    }

    /// How long the run has lasted, in seconds. 0 if there is none.
    var length: TimeInterval {
        guard let start, let latest = recent.last else { return 0 }
        return latest.time.timeIntervalSince(start)
    }

    /// Whether the run is long enough, and its last 4 minutes deep enough, for a cue.
    var isDeepSleep: Bool {
        guard let latest = recent.last, length >= Self.span else { return false }
        let average = recent.reduce(0) { $0 + $1.pDeep } / Double(recent.count)
        return average >= Self.lowestAverage - Self.rounding && latest.pDeep >= Self.lowestLatest
    }
}
