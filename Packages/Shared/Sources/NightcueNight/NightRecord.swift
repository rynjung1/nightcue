import Foundation
import NightcueCore

/// What is written down of the running night. All sleeps of a study day share one record, so a night goes on
/// with an earlier one if there is one.
struct NightRecord {
    private(set) var summary: NightSummary
    /// Goes up with every change of ``summary``.
    private(set) var changeCount = 0

    /// What the first cue of this night puts into an earlier record; nil if there is nothing to put in.
    private var newPlan: NightPlan?
    /// When the sleep's first night started.
    private let sleepStart: Date
    /// The first one that Sensing gave tonight.
    private var onset: Date?
    /// What the estimate before gave as reasons to stop.
    private var lastReasons: [StopReason] = []

    /// - Parameters:
    ///   - earlier: The record that goes on; nil if this is the first night of the study day.
    ///   - plan: Tonight's plan, with the whole cue time of the study day.
    ///   - time: When this night starts.
    init(
        continuing earlier: NightSummary?, plan: NightPlan, subjects: [Subject], sleepStart: Date,
        time: Date
    ) {
        self.sleepStart = sleepStart
        guard var summary = earlier else {
            summary = NightSummary(
                plan: plan, lightsOut: time, sleepOnset: nil, cues: [], stops: [], healthStages: [])
            return
        }
        // The night goes on, so its earlier end is none.
        summary.stops.removeAll { $0 == .userEnded }
        self.summary = summary

        var plan = plan
        let control = subjects.first { $0.id == plan.uncuedControl }
        if let control, summary.cues.contains(where: { $0.signatureID == control.signatureID }) {
            plan.uncuedControl = nil
        }
        newPlan = plan
    }

    /// Adds a cue that was played. The first one makes this night's plan the one that the record tells of.
    mutating func add(_ cue: CueEvent) {
        if let newPlan {
            summary.plan = newPlan
            // The record's times are of an earlier sleep, for example a nap.
            if summary.lightsOut < sleepStart {
                summary.lightsOut = sleepStart
                summary.sleepOnset = nil
            }
            summary.sleepOnset = summary.sleepOnset ?? onset
            self.newPlan = nil
        }
        summary.cues.append(cue)
        changeCount += 1
    }

    /// Notes when the user fell asleep. Only the first time counts, and an earlier record shows it with the
    /// first cue.
    mutating func add(onset: Date) {
        // One that is no number could not be saved.
        guard self.onset == nil, onset.timeIntervalSinceReferenceDate.isFinite else { return }
        self.onset = onset
        guard newPlan == nil, summary.sleepOnset == nil else { return }
        summary.sleepOnset = onset
        changeCount += 1
    }

    /// Adds why an estimate stopped the cues. A reason that goes on, such as a lost microphone, comes with
    /// every estimate and is written once.
    mutating func add(stopsOfEstimate reasons: [StopReason]) {
        write(reasons.filter { !lastReasons.contains($0) })
        lastReasons = reasons
    }

    /// Adds why an event stopped the cues.
    mutating func add(stopsOfEvent reasons: [StopReason]) {
        write(reasons)
    }

    /// Adds that the user ended the night, and that it was fine until then.
    mutating func addEndByUser() {
        write([.userEnded])
    }

    private mutating func write(_ stops: [StopReason]) {
        guard !stops.isEmpty else { return }
        summary.stops += stops
        changeCount += 1
    }
}
