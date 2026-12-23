import Foundation
import NightcueCore
import NightcuePolicy

/// The user falls asleep at this moment in every test. Times in the tests are seconds after it.
let onset = Date(timeIntervalSince1970: 1_700_000_000.25)

func makePlan(
    _ cued: [(String, Double)] = [("sig-01", 1)], adaptation: Bool = false,
    window: ClosedRange<TimeInterval> = 900...10_800, interval: TimeInterval = 10,
    maxCueTime: TimeInterval = 1_800, ceiling: Double = -40
) -> NightPlan {
    NightPlan(
        night: onset - 20_000,
        cued: cued.map {
            SubjectWeight(
                subjectID: UUID(), signatureID: SignatureID(rawValue: $0.0), weight: $0.1)
        },
        uncuedControl: nil, isAdaptationNight: adaptation,
        controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: window,
        cueInterval: interval, maxCueTime: maxCueTime, ceiling: DBFS(value: ceiling))
}

/// Feeds one controller and keeps what it answers.
struct NightRig {
    struct Cue {
        var time: TimeInterval
        var sound: String
        var level: Double
    }

    private var controller: CueController
    private(set) var cues: [Cue] = []
    private(set) var stops: [(time: TimeInterval, reason: StopReason)] = []

    init(_ plan: NightPlan) { controller = CueController(plan: plan) }

    @discardableResult
    mutating func estimate(
        at time: TimeInterval, pDeep: Double = 1, onset known: Date? = onset,
        stirring: Bool = false, signalOK: Bool = true
    ) -> [CueAction] {
        keep(
            controller.handle(
                SleepEstimate(
                    time: onset + time, sleepOnset: known, pDeep: pDeep, stirring: stirring,
                    signalOK: signalOK)), at: time)
    }

    @discardableResult
    mutating func event(_ event: AudioEvent, at time: TimeInterval) -> [CueAction] {
        keep(controller.handle(event), at: time)
    }

    /// Sends calm estimates from `start` up to, but not including, `end`.
    mutating func sleep(
        from start: TimeInterval, to end: TimeInterval, every spacing: TimeInterval = 5,
        pDeep: Double = 1, onset known: Date? = onset
    ) {
        for time in stride(from: start, to: end, by: spacing) {
            estimate(at: time, pDeep: pDeep, onset: known)
        }
    }

    func cues(from start: TimeInterval, to end: TimeInterval) -> Int {
        cues.filter { $0.time >= start && $0.time < end }.count
    }

    private mutating func keep(_ actions: [CueAction], at time: TimeInterval) -> [CueAction] {
        for action in actions {
            switch action {
            case .play(let sound, let level):
                cues.append(Cue(time: time, sound: sound.rawValue, level: level.value))
            case .stopCues(let reason): stops.append((time, reason))
            case .lowerCeiling: break
            }
        }
        return actions
    }
}
