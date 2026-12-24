import Foundation
import NightcueCore

/// Decides, estimate by estimate, when to play a cue tonight, which one, and when to stop.
///
/// It plays only in deep sleep, inside the plan's window and up to its cap, and never above its
/// ceiling. Stirring soon after a cue lowers that ceiling for the rest of the night, and after
/// stirring or an interruption cues wait for 5 calm minutes. A plan with limits that make no sense
/// plays nothing, but causes to stop still do.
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

    /// How long cues stay off after stirring or an interruption, in seconds.
    private static let wait: TimeInterval = 300
    /// What stirring costs if a cue may have caused it, in decibels.
    private static let reduction = 3.0
    /// Stirring this long after a cue, in observed seconds, still counts as caused by it.
    private static let blameTime: TimeInterval = 60
    /// The longest step between two estimates that counts as observed, in seconds.
    private static let longestStep: TimeInterval = 60

    private let plan: NightPlan
    /// Tonight's current ceiling, at which every cue plays. It only goes down.
    private var level: DBFS
    /// In plan order. Empty if nothing may play tonight.
    private var sounds: [Sound]
    private var calmRun = CalmRun()
    private var cueCount = 0
    private var lastCue: Date?
    private var lastEstimate: Date?
    /// The latest time seen since the last cue, that of the cue included.
    private var latestSinceCue: Date?
    /// The seconds between estimates since the last cue, each counted once, without jumps and gaps.
    /// After one of those nobody knows how long ago the cue was, so it stays to blame.
    private var observedSinceCue: TimeInterval = 0
    /// Whether a cue has played since the ceiling was last lowered.
    private var hasUnansweredCue = false
    /// When the latest wait began. It only moves later, so a clock that goes back can't shorten it.
    private var waitStart: Date?
    /// Whether a wait begins at the next estimate, because its cause had no usable time.
    private var isWaitPending = false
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

    /// Takes a new sleep estimate and returns what to do now: stops, which a lower ceiling may
    /// follow, or one cue, or nothing.
    public mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        calmRun.add(estimate)
        observe(estimate.time)
        updateWait(at: estimate)

        var stops: [CueAction] = []
        if estimate.stirring { stops.append(.stopCues(.stirring)) }
        if !estimate.signalOK { stops.append(.stopCues(.signalLost)) }
        if !isFinished, let reason = finalStop(at: estimate) {
            isFinished = true
            stops.append(.stopCues(reason))
        }
        if estimate.stirring, mayBlameCue {
            hasUnansweredCue = false
            level = DBFS(value: max(level.value - Self.reduction, -160))
            return stops + [.lowerCeiling(byDecibels: Self.reduction)]
        }
        guard stops.isEmpty else { return stops }

        guard mayCue(at: estimate), let next = nextSound() else { return [] }
        sounds[next].count += 1
        cueCount += 1
        lastCue = estimate.time
        latestSinceCue = estimate.time
        observedSinceCue = 0
        hasUnansweredCue = true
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
            isWaitPending = true
            return []
        }
    }

    // MARK: After a disturbance

    private mutating func updateWait(at estimate: SleepEstimate) {
        if estimate.stirring { isWaitPending = true }
        guard isWaitPending, estimate.time.timeIntervalSinceReferenceDate.isFinite else { return }
        isWaitPending = false
        waitStart = max(waitStart ?? estimate.time, estimate.time)
    }

    /// Whether 5 calm minutes have yet to pass. They must have been observed: movement can't be seen
    /// while the signal is lost, so once there has been a wait, the calm run must be as long too.
    private func isWaiting(at time: Date) -> Bool {
        guard !isWaitPending else { return true }
        guard let waitStart else { return false }
        return time.timeIntervalSince(waitStart) < Self.wait || calmRun.length < Self.wait
    }

    /// Whether stirring now may come from a cue that hasn't lowered the ceiling yet.
    private var mayBlameCue: Bool {
        hasUnansweredCue && observedSinceCue <= max(Self.blameTime, plan.cueInterval)
    }

    private mutating func observe(_ time: Date) {
        let previous = lastEstimate
        lastEstimate = time
        // An infinite latest time would stop the count until the next cue.
        guard time.timeIntervalSinceReferenceDate.isFinite else { return }
        let latest = latestSinceCue ?? time
        latestSinceCue = max(latest, time)
        // Written so that a step from a time that is not finite adds nothing.
        guard let previous, (0...Self.longestStep).contains(time.timeIntervalSince(previous))
        else { return }
        // After a late estimate, the seconds up to the latest time were already counted.
        observedSinceCue += max(0, time.timeIntervalSince(latest))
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
        guard !isFinished, !routeHasChanged, !isInterrupted, !isAtCap,
            !isWaiting(at: estimate.time), calmRun.isDeepSleep, let onset = estimate.sleepOnset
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
