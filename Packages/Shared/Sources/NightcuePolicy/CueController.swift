import Foundation
import NightcueCore

/// Decides, estimate by estimate, when to play a cue tonight, which one, and when to stop.
///
/// It plays only in deep sleep, inside the plan's window and up to its cap, and never above its
/// ceiling. A plan with limits that make no sense plays nothing, but causes to stop still do.
///
/// It is a pure function of the plan and what it has been given: the only time it knows is
/// `SleepEstimate.time`.
public struct CueController: CueControlling {
    /// A sound that may play tonight, and how often it has.
    private struct Sound: Sendable {
        let signature: SignatureID
        /// Its share of tonight's cues, 0...1.
        let share: Double
        var count = 0
    }

    /// Below this many cues, a difference between two sounds is only rounding.
    private static let rounding = 1e-9

    private let plan: NightPlan
    private let level: DBFS
    /// In plan order. Empty if nothing may play tonight.
    private var sounds: [Sound]
    private var calmRun = CalmRun()
    private var cueCount = 0
    private var lastCue: Date?
    /// Set at the cap or the window's end, and never unset.
    private var isFinished = false
    /// Never unset: the ceiling was measured on the old output.
    private var routeHasChanged = false
    private var isInterrupted = false

    /// Creates a controller for one night.
    public init(plan: NightPlan) {
        self.plan = plan
        level = DBFS(value: max(plan.ceiling.value, -160))
        sounds = Self.hasUsableLimits(plan) ? Self.sounds(for: plan) : []
    }

    /// Takes a new sleep estimate and returns what to do now: stops, or at most one cue, or nothing.
    public mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        calmRun.add(estimate)

        var stops: [CueAction] = []
        if estimate.stirring { stops.append(.stopCues(.stirring)) }
        if !estimate.signalOK { stops.append(.stopCues(.signalLost)) }
        if !isFinished, let reason = finalStop(at: estimate) {
            isFinished = true
            stops.append(.stopCues(reason))
        }
        guard stops.isEmpty else { return stops }

        guard mayCue(at: estimate), let next = nextSound() else { return [] }
        sounds[next].count += 1
        cueCount += 1
        lastCue = estimate.time
        return [.play(sounds[next].signature, level: level)]
    }

    /// Takes an audio event and returns what to do now: a stop, or nothing.
    public mutating func handle(_ event: AudioEvent) -> [CueAction] {
        switch event {
        case .routeChanged:
            routeHasChanged = true
            return [.stopCues(.routeChanged)]
        case .interruptionBegan:
            isInterrupted = true
            return [.stopCues(.interrupted)]
        case .interruptionEnded:
            isInterrupted = false
            return []
        }
    }

    // MARK: When

    /// Whether another cue would go over the cap.
    private var isAtCap: Bool { Double(cueCount + 1) * plan.cueInterval > plan.maxCueTime }

    /// Why the night's cues are over, if they are. The last cue gets a whole interval to sound.
    private func finalStop(at estimate: SleepEstimate) -> StopReason? {
        if isAtCap, let lastCue,
            estimate.time.timeIntervalSince(lastCue) >= plan.cueInterval
        {
            return .capReached
        }
        if let onset = estimate.sleepOnset,
            estimate.time.timeIntervalSince(onset) > plan.cueWindow.upperBound
        {
            return .windowEnded
        }
        return nil
    }

    private func mayCue(at estimate: SleepEstimate) -> Bool {
        guard !isFinished, !routeHasChanged, !isInterrupted, !isAtCap, calmRun.isDeepSleep,
            let onset = estimate.sleepOnset
        else { return false }
        let sinceOnset = estimate.time.timeIntervalSince(onset)
        guard sinceOnset >= 0, plan.cueWindow.contains(sinceOnset) else { return false }
        guard let lastCue else { return true }
        return estimate.time.timeIntervalSince(lastCue) >= plan.cueInterval
    }

    // MARK: What

    /// The sound furthest behind its share of the cues; the first in the plan if several are.
    private func nextSound() -> Int? {
        let behind = sounds.map { $0.share * Double(cueCount + 1) - Double($0.count) }
        guard let most = behind.max() else { return nil }
        return behind.firstIndex { $0 >= most - Self.rounding }
    }

    private static func hasUsableLimits(_ plan: NightPlan) -> Bool {
        plan.ceiling.value.isFinite && plan.ceiling.value <= 0
            && plan.cueInterval.isFinite && plan.cueInterval > 0
            && plan.maxCueTime.isFinite && plan.maxCueTime >= plan.cueInterval
    }

    private static func sounds(for plan: NightPlan) -> [Sound] {
        if plan.isAdaptationNight { return [Sound(signature: plan.controlSignature, share: 1)] }
        let usable = plan.cued.filter { $0.weight.isFinite && $0.weight > 0 }
        // The rest share the whole night when a weight is left out.
        let total = usable.reduce(0) { $0 + $1.weight }
        return usable.map { Sound(signature: $0.signatureID, share: $0.weight / total) }
    }
}
