import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Tasks 2, 2b, 8 and 9: thousands of made-up nights, each answer compared with the rules worked out separately here.

/// The same numbers for the same seed, so a failure can be repeated.
private struct Dice {
    private var state: UInt64
    init(seed: Int) { state = UInt64(seed) }

    mutating func roll() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((mixed ^ (mixed >> 31)) >> 11) / Double(1 << 53)
    }
    mutating func chance(_ share: Double) -> Bool { roll() < share }
    mutating func pick<T>(_ values: [T]) -> T { values[Int(roll() * Double(values.count))] }
}

/// The rules of tasks 1, 2, 2b, 8 and 9, kept as plain facts about the night so far.
private struct Rulebook {
    let plan: NightPlan
    var recent: [(time: Double, pDeep: Double)] = []
    var runStart: Double?
    var cues: [Double] = []
    var reductions = 0
    var answeredCues = 0
    /// Every estimate's time since the last cue, that of the cue first.
    var timesSinceCue: [Double] = []
    var quietSince = -Double.infinity
    var waitsForEstimate = false
    var interrupted = false
    var routeChanged = false
    var finished = false

    mutating func answer(_ event: AudioEvent) -> [CueAction] {
        switch event {
        case .routeChanged:
            routeChanged = true
            return [.stopCues(.routeChanged)]
        case .interruptionBegan:
            interrupted = true
            return [.stopCues(.interrupted)]
        case .interruptionEnded:
            interrupted = false
            waitsForEstimate = true
            return []
        }
    }

    /// The expected stops and lowering, or nil if a cue is due.
    mutating func answer(_ estimate: SleepEstimate, at time: Double) -> [CueAction]? {
        if let last = recent.last, time < last.time || time - last.time > 60 {
            (recent, runStart) = ([], nil)
        }
        if estimate.signalOK, (0...1).contains(estimate.pDeep) {
            runStart = runStart ?? time
            recent.removeAll { $0.time == time }
            recent.append((time, estimate.pDeep))
            recent.removeAll { time - $0.time >= 240 }
        } else {
            (recent, runStart) = ([], nil)
        }
        if waitsForEstimate || estimate.stirring { quietSince = max(quietSince, time) }
        waitsForEstimate = false
        if !timesSinceCue.isEmpty { timesSinceCue.append(time) }

        let sinceOnset = estimate.sleepOnset.map { estimate.time.timeIntervalSince($0) }
        let sinceCue = cues.last.map { time - $0 } ?? .infinity
        let atCap = Double(cues.count + 1) * plan.cueInterval > plan.maxCueTime
        var actions: [CueAction] = []
        if estimate.stirring { actions.append(.stopCues(.stirring)) }
        if !estimate.signalOK { actions.append(.stopCues(.signalLost)) }
        if !finished {
            if atCap, sinceCue >= plan.cueInterval {
                finished = true
                actions.append(.stopCues(.capReached))
            } else if let sinceOnset, sinceOnset > plan.cueWindow.upperBound {
                finished = true
                actions.append(.stopCues(.windowEnded))
            }
        }
        if estimate.stirring, cues.count > answeredCues,
            observedSinceCue(timesSinceCue) <= max(60, plan.cueInterval)
        {
            answeredCues = cues.count
            reductions += 1
            actions.append(.lowerCeiling(byDecibels: 3))
        }
        guard actions.isEmpty, !finished, !atCap, !interrupted, !routeChanged,
            sinceCue >= plan.cueInterval, time - quietSince >= 300,
            let sinceOnset, plan.cueWindow.contains(sinceOnset),
            let runStart, time - runStart >= (quietSince.isFinite ? 300 : 240),
            estimate.pDeep >= 0.85
        else { return actions }
        let average = recent.reduce(0) { $0 + $1.pDeep } / Double(recent.count)
        guard average >= 0.9 - 1e-9 else { return actions }
        cues.append(time)
        timesSinceCue = [time]
        return nil
    }
}

/// The length of all steps of up to 60 s forward, laid over each other so that no second counts twice, and without what lies
/// before the latest time seen.
private func observedSinceCue(_ times: [Double]) -> Double {
    var total = 0.0
    for index in times.indices.dropFirst() {
        let latest = times[..<index].max() ?? times[0]
        let step = times[index] - times[index - 1]
        if (0...60).contains(step), times[index] > latest { total += times[index] - latest }
    }
    return total
}

private struct Tally {
    var cues = 0
    var lowered = 0
    var problem: String?
}

private func runNight(seed: Int) -> Tally {
    var dice = Dice(seed: seed)
    let plan = makePlan(
        [("sig-01", 0.7), ("sig-02", 0.3)], window: 300...dice.pick([900, 2_000, 4_000]),
        interval: dice.pick([10, 7, 12.5, 90]), maxCueTime: dice.pick([95, 400, 1_800]))
    let spacing = dice.pick([5.0, 10, 20])
    let trouble = dice.pick([0, 0.003, 0.01])
    var (controller, twin) = (CueController(plan: plan), CueController(plan: plan))
    var rules = Rulebook(plan: plan)
    var tally = Tally()
    var time = 0.0
    var onsetShift = 0.0
    var clockJumps = 0
    while time < 3_600 {
        time += dice.chance(trouble) ? dice.pick([0, 55, 60, 61, 200, 4_000]) : spacing
        if clockJumps < 3, dice.chance(trouble / 6) {
            clockJumps += 1
            time -= dice.pick([5, 30, 200, 600])
        }
        if dice.chance(trouble / 3) { onsetShift = dice.pick([0, 200, -200]) }
        if dice.chance(trouble / 2) {
            let event = dice.pick(
                [AudioEvent.interruptionBegan, .interruptionEnded, .interruptionEnded])
            let sent = dice.chance(0.05) ? .routeChanged : event
            let (answer, expected) = (controller.handle(sent), rules.answer(sent))
            if answer != expected || twin.handle(sent) != answer {
                tally.problem = "seed \(seed), \(time) s: \(answer), expected \(expected)"
                return tally
            }
        }
        let estimate = SleepEstimate(
            time: onset + time, sleepOnset: time < 100 ? nil : onset + onsetShift,
            pDeep: dice.chance(trouble)
                ? dice.pick([0, 0.5, 0.84, .nan, 1.5]) : dice.pick([1, 1, 0.95, 0.9, 0.86]),
            stirring: dice.chance(trouble), signalOK: !dice.chance(trouble / 2))
        let answer = controller.handle(estimate)
        let expected = rules.answer(estimate, at: time)
        let level = max(-160, -40 - 3 * Double(rules.reductions))
        var isRight = twin.handle(estimate) == answer
        if let expected {
            isRight = isRight && answer == expected
            if expected.contains(.lowerCeiling(byDecibels: 3)) { tally.lowered += 1 }
        } else if answer.count == 1, case .play(let sound, let played) = answer[0] {
            isRight = isRight && played.value == level
            isRight = isRight && ["sig-01", "sig-02"].contains(sound.rawValue)
            tally.cues += 1
        } else {
            isRight = false
        }
        if !isRight {
            let wanted = expected.map { "\($0)" } ?? "a cue at \(level)"
            tally.problem = "seed \(seed), \(time) s: \(answer), expected \(wanted)"
            return tally
        }
    }
    return tally
}

@Test(arguments: 0..<8)
func generatedNightsFollowEveryRule(part: Int) {
    let nights = (0..<250).map { runNight(seed: part * 250 + $0) }
    let problems = nights.compactMap(\.problem)
    #expect(problems.isEmpty, "\(problems.count) nights, first: \(problems.first ?? "")")
    // Without cues and disturbances the nights would prove nothing.
    #expect(nights.reduce(0) { $0 + $1.cues } > 1_000)
    #expect(nights.reduce(0) { $0 + $1.lowered } > 20)
}
