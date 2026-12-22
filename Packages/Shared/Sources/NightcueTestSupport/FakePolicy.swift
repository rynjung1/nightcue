#if DEBUG

import Foundation
import NightcueCore

/// A ``NightPlanning`` that always returns the same plan, for the night and ceiling it is given.
public final class FakeNightPlanner: NightPlanning {
    /// A call the planner received.
    public enum Call: Sendable {
        /// A call to `plan`.
        case plan(
            night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
            ceiling: DBFS)
    }

    private let plan: NightPlan
    private let log = Locked(CallLog<Call>())

    /// Creates a planner that returns `plan`, with `night` and `ceiling` replaced on each call.
    public init(plan: NightPlan) {
        self.plan = plan
    }

    /// Every call so far, oldest first.
    public var calls: [Call] { log.withLock { $0.calls } }

    /// Returns the fixed plan for this night and ceiling.
    public func plan(
        night: Date, sessions: [StudySession], subjects: [Subject],
        history: [NightSummary], ceiling: DBFS
    ) -> NightPlan {
        log.withLock {
            $0.record(
                .plan(
                    night: night, sessions: sessions, subjects: subjects, history: history,
                    ceiling: ceiling))
        }
        var tonight = plan
        tonight.night = night
        tonight.ceiling = ceiling
        return tonight
    }
}

/// A ``CueControlling`` that follows a script, or a plan in the simplest way the contract allows.
public struct FakeCueController: CueControlling {
    private enum Mode: Sendable {
        case script(ArraySlice<[CueAction]>)
        case plan(PlanFollower)
    }

    private var mode: Mode

    /// Creates a controller that returns one entry of `script` per call, exactly as given, whatever
    /// the input. After the last entry it returns nothing.
    public init(script: [[CueAction]]) {
        mode = .script(script[...])
    }

    /// Creates a controller that obeys the invariants for `plan`. It cues at the ceiling whenever
    /// they allow it, ignores `pDeep`, and never lowers the ceiling.
    public init(plan: NightPlan) {
        mode = .plan(PlanFollower(plan: plan))
    }

    /// Takes a new sleep estimate and returns what to do now.
    public mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        next { $0.handle(estimate) }
    }

    /// Takes an audio event and returns what to do now.
    public mutating func handle(_ event: AudioEvent) -> [CueAction] {
        next { $0.handle(event) }
    }

    private mutating func next(_ follow: (inout PlanFollower) -> [CueAction]) -> [CueAction] {
        switch mode {
        case .script(var script):
            let actions = script.popFirst() ?? []
            mode = .script(script)
            return actions
        case .plan(var follower):
            let actions = follow(&follower)
            mode = .plan(follower)
            return actions
        }
    }
}

/// The smallest controller that obeys every invariant in docs/CONTRACTS.md.
private struct PlanFollower: Sendable {
    /// The sounds tonight may use, with their share of cues and how often each has played.
    private var sounds: [(signature: SignatureID, weight: Double, count: Int)]
    private let plan: NightPlan
    /// Nil if the plan's ceiling is not a valid level; then nothing is ever played.
    private let level: DBFS?
    private var cueCount = 0
    private var lastCue: Date?
    private var routeChanged = false
    private var interrupted = false

    init(plan: NightPlan) {
        self.plan = plan
        sounds =
            plan.isAdaptationNight
            ? [(plan.controlSignature, 1, 0)]
            : plan.cued.filter { $0.weight > 0 }.map { ($0.signatureID, $0.weight, 0) }
        let ceiling = plan.ceiling.value
        level = ceiling.isFinite && ceiling <= 0 ? DBFS(value: max(ceiling, -160)) : nil
    }

    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        var stops: [CueAction] = []
        if estimate.stirring { stops.append(.stopCues(.stirring)) }
        if !estimate.signalOK { stops.append(.stopCues(.signalLost)) }
        guard stops.isEmpty else { return stops }

        guard let level, let index = nextSound(), mayCue(at: estimate) else { return [] }
        sounds[index].count += 1
        cueCount += 1
        lastCue = estimate.time
        return [.play(sounds[index].signature, level: level)]
    }

    mutating func handle(_ event: AudioEvent) -> [CueAction] {
        switch event {
        case .routeChanged:
            routeChanged = true
            return [.stopCues(.routeChanged)]
        case .interruptionBegan:
            interrupted = true
            return [.stopCues(.interrupted)]
        case .interruptionEnded:
            interrupted = false
            return []
        }
    }

    private func mayCue(at estimate: SleepEstimate) -> Bool {
        guard !routeChanged, !interrupted, let onset = estimate.sleepOnset else { return false }
        let sinceOnset = estimate.time.timeIntervalSince(onset)
        let gapIsLongEnough =
            lastCue.map { estimate.time.timeIntervalSince($0) >= plan.cueInterval } ?? true
        return plan.cueWindow.contains(sinceOnset) && gapIsLongEnough
            && Double(cueCount + 1) * plan.cueInterval <= plan.maxCueTime
    }

    /// The sound furthest behind its share of the cues; the first one if several are level.
    private func nextSound() -> Int? {
        let behind = sounds.map { $0.weight * Double(cueCount + 1) - Double($0.count) }
        guard let most = behind.max() else { return nil }
        return behind.firstIndex(of: most)
    }
}

#endif
