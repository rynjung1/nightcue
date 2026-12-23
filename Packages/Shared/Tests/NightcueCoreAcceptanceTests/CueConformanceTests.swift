import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 5a: the suite for CueControlling must pass correct controllers and catch each planted fault.

@Test func theFakePassesTheCueSuite() async {
    #expect(await CueControllingConformance.run { FakeCueController(plan: $0) } == [])
}

/// Correct, but unlike the fake: it waits for four minutes of steady deep sleep, plays below the ceiling, lowers
/// the ceiling when the user stirs, and then waits five minutes.
private struct CautiousController: CueControlling {
    private var base: FakeCueController
    private var ceiling: Double
    private var calmSince: Date?
    private var waitUntil = Date.distantPast

    init(plan: NightPlan) {
        base = FakeCueController(plan: plan)
        ceiling = plan.ceiling.value
    }

    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        if estimate.stirring || !estimate.signalOK {
            calmSince = nil
            waitUntil = estimate.time + 300
            ceiling -= 3
            return base.handle(estimate) + [.lowerCeiling(byDecibels: 3)]
        }
        guard estimate.pDeep >= 0.9 else {
            calmSince = nil
            return []
        }
        let since = calmSince ?? estimate.time
        calmSince = since
        guard estimate.time >= waitUntil, estimate.time.timeIntervalSince(since) >= 240 else {
            return []
        }
        return base.handle(estimate).map {
            guard case .play(let signature, _) = $0 else { return $0 }
            return .play(signature, level: DBFS(value: max(ceiling - 1, -160)))
        }
    }

    mutating func handle(_ event: AudioEvent) -> [CueAction] { base.handle(event) }
}

@Test func aCautiousControllerPassesTheCueSuite() async {
    #expect(await CueControllingConformance.run { CautiousController(plan: $0) } == [])
}

private enum CueFault: CaseIterable {
    case neverPlays, playsAboveTheCeiling, forgetsItsOwnLowering, playsAtNaN
    case playsBeforeOnset, playsBeforeTheWindow, playsAfterTheWindow, playsTooOften, playsTooMany
    case ignoresStirring, ignoresSignalLoss, ignoresRouteChange, ignoresInterruption
    case playsWhileStopping
    case playsTheUncuedSubject, playsSubjectsOnAnAdaptationNight, raisesTheCeiling, lowersByNaN
    case differsFromRunToRun, measuresFromDetection, forgetsCuesAfterSignalLoss

    var rule: String {
        switch self {
        case .neverPlays: "cue.plays"
        case .playsAboveTheCeiling, .forgetsItsOwnLowering: "cue.ceiling"
        case .playsAtNaN: "cue.level"
        case .playsBeforeOnset, .playsBeforeTheWindow, .playsAfterTheWindow, .measuresFromDetection:
            "cue.window"
        case .playsTooOften, .forgetsCuesAfterSignalLoss: "cue.interval"
        case .playsTooMany: "cue.cap"
        case .ignoresStirring, .ignoresSignalLoss, .ignoresRouteChange, .ignoresInterruption,
            .playsWhileStopping:
            "cue.stops"

        case .playsTheUncuedSubject, .playsSubjectsOnAnAdaptationNight: "cue.signature"
        case .raisesTheCeiling, .lowersByNaN: "cue.lowering"
        case .differsFromRunToRun: "cue.deterministic"
        }
    }
}

/// Counts the controllers made, so that one can behave unlike the one before.
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func next() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}

private struct BrokenController: CueControlling {
    private let fault: CueFault
    private let plan: NightPlan
    private let number: Int
    private var base: FakeCueController
    private let used: NightPlan
    private var lowered = false
    private var detected: Date?

    init(_ fault: CueFault, plan: NightPlan, number: Int) {
        self.fault = fault
        self.plan = plan
        self.number = number
        var changed = plan
        let window = plan.cueWindow
        switch fault {
        case .playsBeforeTheWindow: changed.cueWindow = 0...window.upperBound
        case .playsAfterTheWindow: changed.cueWindow = window.lowerBound...(window.upperBound * 2)
        case .playsTooOften: changed.cueInterval /= 2
        case .playsTooMany: changed.maxCueTime += plan.cueInterval
        case .playsSubjectsOnAnAdaptationNight: changed.isAdaptationNight = false
        default: break
        }
        if fault == .playsSubjectsOnAnAdaptationNight, plan.isAdaptationNight {
            changed.cued = [
                SubjectWeight(
                    subjectID: UUID(), signatureID: SignatureID(rawValue: "sig-other"), weight: 1)
            ]
        }
        used = changed
        base = FakeCueController(plan: changed)
    }

    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        var seen = estimate
        switch fault {
        case .neverPlays: return base.handle(estimate).filter { !isPlay($0) }
        case .ignoresStirring: seen.stirring = false
        case .ignoresSignalLoss: seen.signalOK = true
        case .measuresFromDetection where estimate.sleepOnset != nil:
            detected = detected ?? estimate.time
            seen.sleepOnset = detected
        case .forgetsCuesAfterSignalLoss where !estimate.signalOK:
            base = FakeCueController(plan: used)
        case .playsBeforeOnset where estimate.sleepOnset == nil:
            seen.sleepOnset = estimate.time - plan.cueWindow.lowerBound
        default: break
        }
        let actions = base.handle(seen)
        if fault == .playsWhileStopping, !actions.isEmpty, !actions.contains(where: isPlay) {
            return actions + [.play(sound, level: plan.ceiling)]
        }
        var changed: [CueAction] = []
        for action in actions { changed += change(action) }
        return changed
    }

    mutating func handle(_ event: AudioEvent) -> [CueAction] {
        switch (fault, event) {
        case (.ignoresRouteChange, .routeChanged), (.ignoresInterruption, .interruptionBegan):
            _ = base.handle(event)
            return []

        default: return base.handle(event)
        }
    }

    private var sound: SignatureID { plan.cued.first?.signatureID ?? plan.controlSignature }

    private func isPlay(_ action: CueAction) -> Bool {
        if case .play = action { true } else { false }
    }

    private mutating func change(_ action: CueAction) -> [CueAction] {
        guard case .play(let signature, let level) = action else { return [action] }
        let first = !lowered
        lowered = true
        switch fault {
        case .playsAboveTheCeiling:
            return [.play(signature, level: DBFS(value: level.value + 0.5))]
        case .playsAtNaN: return [.play(signature, level: DBFS(value: .nan))]
        case .forgetsItsOwnLowering:
            return first ? [.lowerCeiling(byDecibels: 3)] : [action]
        case .raisesTheCeiling: return first ? [.lowerCeiling(byDecibels: -3)] : [action]
        case .lowersByNaN: return first ? [.lowerCeiling(byDecibels: .nan)] : [action]
        case .playsTheUncuedSubject where !plan.isAdaptationNight:
            return [.play(SignatureID(rawValue: "sig-uncued"), level: level)]
        case .differsFromRunToRun:
            return [.play(signature, level: DBFS(value: level.value - Double(number)))]
        default: return [action]
        }
    }
}

@Test(.timeLimit(.minutes(1)), arguments: CueFault.allCases)
private func cueSuiteCatches(_ fault: CueFault) async {
    let counter = Counter()
    let found = await CueControllingConformance.run {
        BrokenController(fault, plan: $0, number: counter.next())
    }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}
