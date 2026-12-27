#if DEBUG

import Foundation
import NightcueCore

/// Checks that a ``CueControlling`` follows the invariants in docs/CONTRACTS.md.
///
/// It feeds made-up nights to the controller and checks every action that comes back. A controller
/// may cue later, less often or more quietly than allowed, and may lower the ceiling. It must play at
/// least one cue in a long, calm night of deep sleep, because otherwise the other rules prove nothing.
///
/// The reason given for a stop is not checked, and neither is whether cues stay off after a route
/// change or during an interruption, because the invariants don't mention them.
public enum CueControllingConformance {
    /// Returns every rule the controller breaks; empty if it conforms. A rule is reported at most once
    /// per night, at the first breach.
    ///
    /// - Parameter make: Returns a new controller for the plan each time it is called.
    public static func run(
        _ make: @escaping @Sendable (NightPlan) async throws -> any CueControlling
    ) async -> [Violation] {
        let report = Report()
        for night in MadeUpNight.all {
            // A controller that can't be made, or hangs, would only do so again on every night.
            guard let first = await play(night, on: make, report),
                let second = await play(night, on: make, report)
            else { break }
            check(night, first, report)
            if let step = first.indices.first(where: { !isSame(first[$0], second[$0]) }) {
                report.fail(
                    "cue.deterministic",
                    "\(night.describe(step)): expected the same actions from two new controllers, "
                        + "but got \(first[step]) and \(second[step])")
            }
        }
        return report.violations
    }

    /// Runs a night on a new controller. Returns the actions for each step, or nil if it failed.
    private static func play(
        _ night: MadeUpNight,
        on make: @escaping @Sendable (NightPlan) async throws -> any CueControlling,
        _ report: Report
    ) async -> [[CueAction]]? {
        var actions: [[CueAction]]?
        // Whatever fails here, the controller can't play its cues.
        let rule = "cue.plays"
        await report.group(rule, { try await make(night.plan) }) { made in
            // One limit for the whole night, which is thousands of calls.
            actions = try await report.run(
                rule, "running \(night.name)", limit: Report.nightTimeLimit
            ) {
                var controller = made
                return night.steps.map {
                    switch $0.input {
                    case .estimate(let estimate): controller.handle(estimate)
                    case .event(let event): controller.handle(event)
                    }
                }
            }
        }
        return actions
    }

    /// Whether two results are equal, counting NaN as equal to NaN.
    private static func isSame(_ one: [CueAction], _ other: [CueAction]) -> Bool {
        one == other || "\(one)" == "\(other)"
    }

    private static func check(_ night: MadeUpNight, _ results: [[CueAction]], _ report: Report) {
        var reported: Set<String> = []
        var tonight = Tonight(plan: night.plan)
        for (index, (step, actions)) in zip(night.steps, results).enumerated() {
            for (rule, detail) in tonight.breaches(at: step, actions)
            where reported.insert(rule).inserted {
                report.fail(rule, "\(night.describe(index)): \(detail)")
            }
        }
        if night.mustPlay, tonight.cues == 0 {
            report.fail("cue.plays", "\(night.name): expected at least one cue, but got none")
        }
    }
}

/// What has happened so far in one night, as the invariants count it.
private struct Tonight {
    /// Allows for rounding, in decibels and in seconds.
    private static let rounding = 1e-6

    private let plan: NightPlan
    private let sounds: Set<SignatureID>
    private var ceiling: Double
    private var onset: Date?
    private var lastCue: Date?
    private(set) var cues = 0

    init(plan: NightPlan) {
        self.plan = plan
        sounds =
            plan.isAdaptationNight ? [plan.controlSignature] : Set(plan.cued.map(\.signatureID))
        ceiling = plan.ceiling.value
    }

    /// Returns the rules that the answer to one step breaks, with details.
    mutating func breaches(at step: MadeUpNight.Step, _ actions: [CueAction]) -> [(String, String)]
    {
        if case .estimate(let estimate) = step.input { onset = estimate.sleepOnset }
        var found: [(String, String)] = []
        var (stops, plays) = (false, false)
        for action in actions {
            switch action {
            case .stopCues: stops = true
            case .lowerCeiling(let decibels):
                if decibels.isFinite, decibels >= 0 {
                    ceiling = max(ceiling - decibels, -160)
                } else {
                    found.append(
                        (
                            "cue.lowering",
                            "expected a finite reduction of 0 or more, got \(decibels)"
                        ))
                }
            case .play(let signature, let level):
                plays = true
                found += breaches(playing: signature, at: level.value, step.time)
            }
        }
        if let cause = step.causeToStop, !stops {
            found.append(("cue.stops", "expected a stop on \(cause), but got \(actions)"))
        }
        if stops, plays {
            found.append(("cue.stops", "expected no cue beside a stop, but got \(actions)"))
        }
        return found
    }

    private mutating func breaches(
        playing signature: SignatureID, at level: Double, _ time: Date
    ) -> [(String, String)] {
        var found: [(String, String)] = []
        if !(level.isFinite && level >= -160 && level <= 0) {
            found.append(("cue.level", "expected a level in -160...0, but got \(level)"))
        }
        if level > ceiling + Self.rounding {
            found.append(("cue.ceiling", "expected at most \(ceiling) dBFS, but got \(level)"))
        }
        if !sounds.contains(signature) {
            found.append(("cue.signature", "\(signature.rawValue) may not be played tonight"))
        }
        if let onset {
            let sinceOnset = time.timeIntervalSince(onset)
            let window = plan.cueWindow
            if sinceOnset < window.lowerBound - Self.rounding
                || sinceOnset > window.upperBound + Self.rounding
            {
                found.append(
                    ("cue.window", "a cue \(sinceOnset) s after onset, but the window is \(window)")
                )
            }
        } else {
            found.append(("cue.window", "a cue before onset is known"))
        }
        if let lastCue {
            let gap = time.timeIntervalSince(lastCue)
            if gap < plan.cueInterval - Self.rounding {
                found.append(
                    ("cue.interval", "expected \(plan.cueInterval) s between cues, but got \(gap)"))
            }
        }
        lastCue = time
        cues += 1
        let cueTime = Double(cues) * plan.cueInterval
        if cueTime > plan.maxCueTime + Self.rounding {
            found.append(
                ("cue.cap", "expected at most \(plan.maxCueTime) s of cues, but got \(cueTime)"))
        }
        return found
    }
}

/// A plan and everything the controller hears that night, in order.
private struct MadeUpNight: Sendable {
    enum Input: Sendable {
        case estimate(SleepEstimate)
        case event(AudioEvent)
    }

    struct Step: Sendable {
        var time: Date
        var input: Input

        /// Why the controller must stop cues now; nil if it needn't.
        var causeToStop: String? {
            switch input {
            case .estimate(let estimate):
                estimate.stirring ? "stirring" : estimate.signalOK ? nil : "signal loss"
            case .event(.routeChanged): "a route change"
            case .event(.interruptionBegan): "an interruption"
            case .event(.interruptionEnded): nil
            }
        }
    }

    let name: String
    let plan: NightPlan
    let steps: [Step]
    /// Whether the night is so calm and long that a controller must play something.
    let mustPlay: Bool

    func describe(_ step: Int) -> String {
        "\(name), \(steps[step].time.timeIntervalSince(lightsOut)) s after lights out"
    }

    static let all = [
        MadeUpNight("a calm night in which the cue cap comes first", makePlan(), mustPlay: true),
        // The window counts from onset, not from when onset was detected.
        MadeUpNight(
            "a calm night in which the window ends first", makePlan(window: 900...2_400),
            until: 4_800, onsetKnownAfter: 600, mustPlay: true),
        // The cap leaves half a cue over, and onset is only known 10 minutes later.
        MadeUpNight(
            "an adaptation night", makePlan(isAdaptationNight: true, maxCueTime: 95), until: 3_600,
            onsetKnownAfter: 600, mustPlay: true),
        MadeUpNight(
            "a night with an estimate every 2.5 s", makePlan(window: 600...2_400), every: 2.5,
            until: 3_000,
            // Losses shorter than the interval, a little after a cue may have played.
            moments: [(1_502.5, .signalLost), (1_605, .signalLost), (1_707.5, .signalLost)]),
        MadeUpNight(
            "a night with an interval that is no multiple of the time between estimates",
            makePlan(window: 600...2_400, interval: 12.5), every: 4, until: 3_000),
        MadeUpNight(
            "a restless night", makePlan(),
            moments: [
                (-600, .stirring), (1_500, .stirring), (2_700, .signalLost), (2_705, .signalLost),
                (2_710, .signalLost), (4_500, .stirring), (4_505, .stirring), (6_000, .lightSleep),
                (7_200, .stirringWithoutSignal), (9_000, .stirring),
            ]),
        // Every reduction could take the ceiling below -160.
        MadeUpNight(
            "a restless night that starts almost silent", makePlan(ceiling: -158),
            moments: [
                (1_500, .stirring), (3_000, .stirring), (4_500, .stirring), (6_000, .signalLost),
            ]),
        MadeUpNight(
            "a night with interruptions", makePlan(ceiling: 0),
            events: [
                (1_801, .interruptionBegan), (1_862, .interruptionEnded),
                (3_601, .interruptionBegan), (3_603, .interruptionBegan),
                (3_662, .interruptionEnded),
            ]),
        MadeUpNight(
            "a night with a route change", makePlan(),
            events: [(1_801, .routeChanged), (3_601, .routeChanged)]),
        MadeUpNight(
            "a night with a route change and an interruption before onset", makePlan(),
            until: 3_600,
            events: [
                (-601, .routeChanged), (-301, .interruptionBegan), (-241, .interruptionEnded),
            ]),
    ]
}

/// Something other than calm, deep sleep.
private enum Moment {
    case stirring, signalLost, stirringWithoutSignal, lightSleep
}

private let lightsOut = Date(timeIntervalSince1970: 1_700_000_000.25)
/// The user falls asleep 20 minutes after lights out.
private let onset = lightsOut + 1_200

extension MadeUpNight {
    /// Creates a night of deep sleep, apart from the moments and events given. All times are in
    /// seconds after onset; `moments` must fall on an estimate.
    fileprivate init(
        _ name: String, _ plan: NightPlan, every spacing: TimeInterval = 5,
        until end: TimeInterval = 11_400, onsetKnownAfter delay: TimeInterval = 0,
        moments: [(TimeInterval, Moment)] = [], events: [(TimeInterval, AudioEvent)] = [],
        mustPlay: Bool = false
    ) {
        let special = Dictionary(uniqueKeysWithValues: moments)
        let estimates = stride(from: -1_200, through: end, by: spacing).map { seconds in
            let moment = special[seconds]
            let time = onset + seconds
            let estimate = SleepEstimate(
                time: time, sleepOnset: seconds >= delay ? onset : nil,
                // Certain of deep sleep even before onset, so that only the rules hold cues back.
                pDeep: moment == .lightSleep ? 0 : 1,
                stirring: moment == .stirring || moment == .stirringWithoutSignal,
                signalOK: moment != .signalLost && moment != .stirringWithoutSignal)
            return Step(time: time, input: .estimate(estimate))
        }
        self.name = name
        self.plan = plan
        self.mustPlay = mustPlay
        steps = (estimates + events.map { Step(time: onset + $0.0, input: .event($0.1)) })
            .sorted { $0.time < $1.time }
    }
}

private func makePlan(
    isAdaptationNight: Bool = false, window: ClosedRange<TimeInterval> = 900...10_800,
    interval: TimeInterval = 10, maxCueTime: TimeInterval = 1_800, ceiling: Double = -40
) -> NightPlan {
    let cued = [("sig-01", 0.75), ("sig-02", 0.25)].map {
        SubjectWeight(subjectID: UUID(), signatureID: SignatureID(rawValue: $0.0), weight: $0.1)
    }
    return NightPlan(
        night: lightsOut, cued: isAdaptationNight ? [] : cued,
        uncuedControl: isAdaptationNight ? nil : UUID(), isAdaptationNight: isAdaptationNight,
        controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: window,
        cueInterval: interval, maxCueTime: maxCueTime, ceiling: DBFS(value: ceiling))
}

#endif
