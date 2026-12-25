import Foundation
import NightcueCore

/// One night while it runs: asks the controller about every estimate and event, one at a time, and does what
/// it answers. It belongs to one actor and is only used there.
///
/// Each night has its own, so an answer of the engine that comes late changes nothing in the next night here.
/// What the engine itself does with a late call is its own part: ``stop(isolation:)`` can't take back a call
/// that the engine already has.
final class RunningNight {
    /// An estimate older than this, in seconds, is no reason to play: an app that was held up would otherwise
    /// play a burst of cues. The controller has no clock and can't tell.
    private static let longestDelay: TimeInterval = 5
    /// How much closer than the plan's interval two cues may begin, in seconds, as estimates can come late.
    private static let haste: TimeInterval = 1
    /// How old the last estimate may be, in seconds, for a night that was fine until its end.
    private static let longestSilence: TimeInterval = 60

    /// The plan that the controller follows, with the cue time that was left.
    let plan: NightPlan
    var summary: NightSummary { record.summary }

    private let engine: any NightAudioEngine
    private let clock: any NightcueClock
    private var controller: any CueControlling
    private var record: NightRecord

    private let saver: RecordSaver
    /// Its number for the saver.
    private let number: Int
    /// The `changeCount` of the record that the saver was given last.
    private var savedChanges = 0
    /// The last one that came, also if it still waits.
    private var lastEstimate: SleepEstimate?

    /// What waits for the controller. Events go first: a call must not wait behind old estimates.
    private var events: [AudioEvent] = []
    private var estimates: [SleepEstimate] = []
    /// Tells ``work(isolation:)`` that something waits. One sign is enough for all that does.
    private let signs = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

    /// The engine's current ceiling. It only goes down.
    private var ceiling: DBFS
    /// False once the ceiling couldn't be lowered: any further cue could be too loud. One that sounds then is
    /// stopped.
    private var mayPlay = true
    /// How many cues have played tonight, and when the last one began, by the clock.
    private var cueCount = 0
    private var lastCue: Date?
    private(set) var isOver = false
    private var tasks: [Task<Void, Never>] = []

    init(
        _ tonight: Tonight, engine: any NightAudioEngine, clock: any NightcueClock,
        controller: any CueControlling, saver: RecordSaver
    ) {
        plan = tonight.plan
        record = tonight.record
        ceiling = tonight.plan.ceiling
        self.engine = engine
        self.clock = clock
        self.controller = controller
        self.saver = saver
        number = saver.beginNight()
    }

    /// Saves the record for the first time, and takes the tasks that feed this night, so that
    /// ``stop(isolation:)`` can cancel them.
    func begin(_ tasks: [Task<Void, Never>], isolation: isolated any Actor) {
        self.tasks = tasks
        save(isolation: isolation)
    }

    /// Ends it at once: the controller isn't asked any more, and the engine gets no further action. One that
    /// it already has isn't waited for, and can't be taken back. Hands over the record to be saved, without
    /// waiting for that. Does nothing the second time.
    func stop(isolation: isolated any Actor) {
        guard !isOver else { return }
        isOver = true
        if let lastEstimate, lastEstimate.signalOK,
            clock.now.timeIntervalSince(lastEstimate.time) <= Self.longestSilence
        {
            record.addEndByUser()
        }
        save(isolation: isolation)
        saver.endNight(isolation: isolation)
        events = []
        estimates = []
        signs.continuation.finish()
        for task in tasks { task.cancel() }
        tasks = []
    }

    // MARK: The record

    private func save(isolation: isolated any Actor) {
        savedChanges = record.changeCount
        saver.save(record.summary, ofNight: number, isolation: isolation)
    }

    /// Called when something comes in, and not once it is dealt with: the engine may take long over that.
    private func saveIfDue(isolation: isolated any Actor) {
        guard saver.isDue else { return }
        if record.changeCount != savedChanges {
            save(isolation: isolation)
        } else {
            saver.tryAgain(isolation: isolation)
        }
    }

    // MARK: What comes in

    func read(_ stream: AsyncStream<AudioEvent>, isolation: isolated any Actor) async {
        for await event in stream where !isOver {
            saveIfDue(isolation: isolation)
            events.append(event)
            signs.continuation.yield()
        }
    }

    func read(_ stream: AsyncStream<SleepEstimate>, isolation: isolated any Actor) async {
        for await estimate in stream where !isOver {
            saveIfDue(isolation: isolation)
            lastEstimate = estimate
            estimates.append(estimate)
            signs.continuation.yield()
        }
    }

    // MARK: What is done

    /// Takes what waits, one by one, until the night is stopped.
    func work(isolation: isolated any Actor) async {
        for await _ in signs.stream {
            while !isOver {
                if !events.isEmpty {
                    let actions = controller.handle(events.removeFirst())
                    let changes = record.changeCount
                    record.add(stopsOfEvent: reasons(in: actions))
                    // At once: iOS may stop the app during a call.
                    if record.changeCount != changes { save(isolation: isolation) }
                    await perform(actions, for: nil, isolation: isolation)
                } else if !estimates.isEmpty {
                    let estimate = estimates.removeFirst()
                    if let onset = estimate.sleepOnset { record.add(onset: onset) }
                    let actions = controller.handle(estimate)
                    record.add(stopsOfEstimate: reasons(in: actions))
                    await perform(actions, for: estimate, isolation: isolation)
                } else {
                    break
                }
            }
        }
    }

    /// The reasons to stop that belong in the record. The controller also counts cues that didn't play, so it
    /// can take the cap for reached when it isn't.
    private func reasons(in actions: [CueAction]) -> [StopReason] {
        let isAtCap = mayPlay && Double(cueCount + 1) * plan.cueInterval > plan.maxCueTime
        return actions.compactMap {
            guard case .stopCues(let reason) = $0 else { return nil }
            return reason == .capReached && !isAtCap ? nil : reason
        }
    }

    /// - Parameter estimate: What the actions answer; nil for an event.
    private func perform(
        _ actions: [CueAction], for estimate: SleepEstimate?, isolation: isolated any Actor
    ) async {
        for action in actions where !isOver {
            switch action {
            case .play(let signature, let level):
                // Without an estimate nobody knows that the user is in deep sleep.
                guard let estimate else { continue }
                await play(signature, level: level, for: estimate, isolation: isolation)
            case .lowerCeiling(let decibels):
                await lowerCeiling(by: decibels, isolation: isolation)
            case .stopCues:
                await engine.stopCues()
            }
        }
    }

    private func play(
        _ signature: SignatureID, level: DBFS, for estimate: SleepEstimate,
        isolation: isolated any Actor
    ) async {
        let now = clock.now
        guard mayPlay, isTime(for: estimate, at: now) else { return }
        do {
            try await engine.play(signature: signature, level: level)
        } catch {
            // Nothing was heard, for example during a call. The night goes on.
            return
        }
        cueCount += 1
        lastCue = now
        // The engine plays no louder than its ceiling, and counts a level below -160 as -160.
        let played = DBFS(value: max(min(level.value, ceiling.value), -160))
        record.add(
            CueEvent(
                time: estimate.time, signatureID: signature, level: played, pDeep: estimate.pDeep))
        // The end didn't wait for this cue, but it did sound.
        if isOver { save(isolation: isolation) }
    }

    /// Whether a cue may begin now. The controller only knows the times of the estimates, and none that waits.
    private func isTime(for estimate: SleepEstimate, at now: Date) -> Bool {
        // False too for a time that is no number.
        guard abs(now.timeIntervalSince(estimate.time)) <= Self.longestDelay else { return false }
        if estimates.contains(where: { $0.stirring || !$0.signalOK }) { return false }
        guard let lastCue else { return true }
        let distance = now.timeIntervalSince(lastCue)
        // Below 0 the clock was set back, and nobody knows the distance.
        return distance < 0 || distance >= plan.cueInterval - Self.haste
    }

    private func lowerCeiling(by decibels: Double, isolation: isolated any Actor) async {
        do {
            ceiling = min(ceiling, try await engine.lowerCeiling(byDecibels: decibels))
        } catch {
            mayPlay = false
            // After the end this could reach the next night.
            if !isOver { await engine.stopCues() }
        }
    }
}
