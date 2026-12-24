import Foundation
import NightcueCore

/// One night while it runs: asks the controller about every estimate and event, one at a time, and does what
/// it answers. It belongs to one actor and is only used there.
///
/// Each night has its own, so an action of an earlier night that comes back late changes nothing in the next.
final class RunningNight {
    /// An estimate older than this, in seconds, is no reason to play: an app that was held up would otherwise
    /// play a burst of cues. The controller has no clock and can't tell.
    private static let longestDelay: TimeInterval = 5

    /// The plan that the controller follows, with the cue time that was left.
    let plan: NightPlan
    var summary: NightSummary { record.summary }

    private let engine: any NightAudioEngine
    private let clock: any NightcueClock
    private var controller: any CueControlling
    private var record: NightRecord

    /// What waits for the controller. Events go first: a call must not wait behind old estimates.
    private var events: [AudioEvent] = []
    private var estimates: [SleepEstimate] = []
    /// Tells ``work(isolation:)`` that something waits. One sign is enough for all that does.
    private let signs = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

    /// The engine's current ceiling. It only goes down.
    private var ceiling: DBFS
    /// The ceiling couldn't be lowered, so any further cue could be too loud.
    private var mayPlay = true
    private(set) var isOver = false
    private var tasks: [Task<Void, Never>] = []

    init(
        _ tonight: Tonight, engine: any NightAudioEngine, clock: any NightcueClock,
        controller: any CueControlling
    ) {
        plan = tonight.plan
        record = tonight.record
        ceiling = tonight.plan.ceiling
        self.engine = engine
        self.clock = clock
        self.controller = controller
    }

    /// Hands over the tasks that feed this night, so that ``stop()`` can cancel them.
    func keep(_ tasks: [Task<Void, Never>]) {
        self.tasks = tasks
    }

    /// Ends it at once: nothing more is asked or played. An action that is still going isn't waited for.
    func stop() {
        isOver = true
        events = []
        estimates = []
        signs.continuation.finish()
        for task in tasks { task.cancel() }
        tasks = []
    }

    // MARK: What comes in

    func read(_ stream: AsyncStream<AudioEvent>, isolation: isolated any Actor) async {
        for await event in stream where !isOver {
            events.append(event)
            signs.continuation.yield()
        }
    }

    func read(_ stream: AsyncStream<SleepEstimate>, isolation: isolated any Actor) async {
        for await estimate in stream where !isOver {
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
                    record.add(stopsOfEvent: Self.reasons(in: actions))
                    await perform(actions, for: nil, isolation: isolation)
                } else if !estimates.isEmpty {
                    let estimate = estimates.removeFirst()
                    if let onset = estimate.sleepOnset { record.add(onset: onset) }
                    let actions = controller.handle(estimate)
                    record.add(stopsOfEstimate: Self.reasons(in: actions))
                    await perform(actions, for: estimate, isolation: isolation)
                } else {
                    break
                }
            }
        }
    }

    private static func reasons(in actions: [CueAction]) -> [StopReason] {
        actions.compactMap { if case .stopCues(let reason) = $0 { reason } else { nil } }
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
        let delay = abs(clock.now.timeIntervalSince(estimate.time))
        // False too for a time that is no number.
        guard mayPlay, delay <= Self.longestDelay else { return }
        do {
            try await engine.play(signature: signature, level: level)
        } catch {
            // Nothing was heard, for example during a call. The night goes on.
            return
        }
        // The engine plays no louder than its ceiling, and counts a level below -160 as -160.
        let played = DBFS(value: max(min(level.value, ceiling.value), -160))
        record.add(
            CueEvent(
                time: estimate.time, signatureID: signature, level: played, pDeep: estimate.pDeep))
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
