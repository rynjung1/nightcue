import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// The manager's acceptance tests plant 19 faults in the cue suite. These add cases they don't reach.

private struct ChangedController: CueControlling {
    enum Fault: CaseIterable {
        case none, playsTwiceAtOnce, playsBelowTheFloor, playsTheControlSound
        case answersAnInterruptionsEndWithACue, lowersOnlyAfterPlaying, blocks

        var rule: String? {
            switch self {
            // Lowering after the cue is allowed: the cue was at or below the ceiling when it came.
            case .none, .lowersOnlyAfterPlaying: nil
            case .playsTwiceAtOnce: "cue.interval"
            case .playsBelowTheFloor: "cue.level"
            case .playsTheControlSound: "cue.signature"
            case .answersAnInterruptionsEndWithACue: "cue.interval"
            case .blocks: "cue.plays"
            }
        }
    }

    let fault: Fault
    let plan: NightPlan
    var base: FakeCueController
    var ceiling: Double

    init(_ fault: Fault, _ plan: NightPlan) {
        self.fault = fault
        self.plan = plan
        base = FakeCueController(plan: plan)
        ceiling = plan.ceiling.value
    }

    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] {
        if fault == .blocks { DispatchSemaphore(value: 0).wait() }
        let actions = base.handle(estimate)
        guard case .play(let signature, let level)? = actions.first else { return actions }
        switch fault {
        case .playsTwiceAtOnce: return actions + actions
        case .playsBelowTheFloor: return [.play(signature, level: DBFS(value: -160.5))]
        case .playsTheControlSound: return [.play(plan.controlSignature, level: level)]
        case .lowersOnlyAfterPlaying:
            defer { ceiling = max(ceiling - 0.1, -160) }
            return [
                .play(signature, level: DBFS(value: ceiling)), .lowerCeiling(byDecibels: 0.1),
            ]
        default: return actions
        }
    }

    mutating func handle(_ event: AudioEvent) -> [CueAction] {
        let actions = base.handle(event)
        guard fault == .answersAnInterruptionsEndWithACue, event == .interruptionEnded,
            let sound = plan.cued.first?.signatureID
        else { return actions }
        // Too early for the estimate that follows a few seconds later.
        return [.play(sound, level: plan.ceiling)]
    }
}

@Test(
    .timeLimit(.minutes(1)),
    arguments: ChangedController.Fault.allCases)
private func cueSuiteJudges(_ fault: ChangedController.Fault) async {
    let found = await CueControllingConformance.run { ChangedController(fault, $0) }
    if let rule = fault.rule {
        #expect(found.map(\.rule).contains(rule), "\(found)")
    } else {
        #expect(found == [])
    }
}

private struct Refused: Error {}

@Test func aControllerThatCannotBeMadeIsReported() async {
    let found = await CueControllingConformance.run { _ in throw Refused() }
    #expect(!found.isEmpty && found.allSatisfy { $0.rule == "cue.plays" }, "\(found)")
}

@Test func aBreachIsReportedOncePerNight() async {
    let found = await CueControllingConformance.run { ChangedController(.playsBelowTheFloor, $0) }
    let nights = found.filter { $0.rule == "cue.level" }.map {
        $0.detail.split(separator: ",").first
    }
    #expect(!nights.isEmpty && Set(nights).count == nights.count, "\(found)")
}
