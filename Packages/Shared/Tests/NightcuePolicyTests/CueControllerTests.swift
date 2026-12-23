import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// What the acceptance tests leave open: my readings of the spec, and odd input.

private let onset = Date(timeIntervalSince1970: 1_700_000_000)

private func plan(
    _ cued: [(String, Double)] = [("a", 1)], window: ClosedRange<TimeInterval> = 900...10_800,
    interval: TimeInterval = 10, maxCueTime: TimeInterval = 1_800
) -> NightPlan {
    NightPlan(
        night: onset - 20_000,
        cued: cued.map {
            SubjectWeight(
                subjectID: UUID(), signatureID: SignatureID(rawValue: $0.0), weight: $0.1)
        },
        uncuedControl: nil, isAdaptationNight: false,
        controlSignature: SignatureID(rawValue: "control"), cueWindow: window,
        cueInterval: interval, maxCueTime: maxCueTime, ceiling: DBFS(value: -40))
}

private func estimate(
    _ time: TimeInterval, pDeep: Double = 1, stirring: Bool = false, signalOK: Bool = true
) -> SleepEstimate {
    SleepEstimate(
        time: onset + time, sleepOnset: onset, pDeep: pDeep, stirring: stirring, signalOK: signalOK)
}

extension CueController {
    /// Sends calm estimates every 5 s, and returns the times and sounds of the cues.
    fileprivate mutating func sleep(
        from start: TimeInterval, to end: TimeInterval
    ) -> [(time: TimeInterval, sound: String)] {
        stride(from: start, to: end, by: 5).flatMap { time in
            handle(estimate(time)).compactMap {
                if case .play(let sound, _) = $0 { (time, sound.rawValue) } else { nil }
            }
        }
    }
}

@Test func aFinalStopIsReturnedAfterACauseAndNotRepeated() {
    var controller = CueController(plan: plan(window: 900...1_200))
    _ = controller.sleep(from: 0, to: 1_205)
    #expect(
        controller.handle(estimate(1_205, stirring: true))
            == [.stopCues(.stirring), .stopCues(.windowEnded)])
    #expect(controller.handle(estimate(1_210)) == [])
}

@Test func theCapIsNamedWhenTheWindowEndsWithIt() {
    var controller = CueController(plan: plan(window: 900...905, maxCueTime: 10))
    #expect(controller.sleep(from: 0, to: 910).count == 1)
    #expect(controller.handle(estimate(910)) == [.stopCues(.capReached)])
    #expect(controller.handle(estimate(915)) == [])
}

@Test func theLastCueIsNotCutOffByTheCap() {
    var controller = CueController(plan: plan(maxCueTime: 10))
    #expect(controller.sleep(from: 0, to: 905).count == 1)
    #expect(controller.handle(estimate(905)) == [])
}

@Test func aWindowThatOpensEarlyStillWaitsForOnset() {
    var controller = CueController(plan: plan(window: -600...600))
    #expect(controller.sleep(from: -900, to: 100).first?.time == 0)
}

@Test func theGapThatBreaksTheRunIsOverAMinute() {
    for (gap, plays) in [(60.0, true), (61, false)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        let answer = controller.handle(estimate(995 + gap))
        #expect(answer.isEmpty == !plays, "a gap of \(gap) s")
    }
}

@Test func aTimeThatGoesBackStartsTheFourMinutesAgain() {
    var controller = CueController(plan: plan(interval: 1))
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(estimate(990))
    #expect(controller.sleep(from: 1_000, to: 1_300).first?.time == 1_230)
}

@Test(arguments: [Double.nan, .infinity, -.infinity])
func aTimeThatIsNotFiniteNeverCues(time: TimeInterval) {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    let answer = controller.handle(estimate(time))
    #expect(!answer.contains { if case .play = $0 { true } else { false } })
    // The run is broken, so the next estimate can't cue either.
    #expect(controller.sleep(from: 1_005, to: 1_240).isEmpty)
}

@Test func roundingDoesNotChangeTheOrderOfEqualSounds() {
    let names = (0..<7).map { "s\($0)" }
    var controller = CueController(plan: plan(names.map { ($0, 1.0 / 7) }))
    let played = controller.sleep(from: 0, to: 2_600).map(\.sound)
    #expect(played.count == 170)
    #expect(played == (0..<170).map { names[$0 % 7] })
}

@Test func weightsThatDoNotSumToOneKeepTheirProportions() {
    var controller = CueController(plan: plan([("a", 6), ("broken", .nan), ("b", 2)]))
    let played = controller.sleep(from: 0, to: 2_695).map(\.sound)
    #expect(played.filter { $0 == "a" }.count == 135)
    #expect(played.filter { $0 == "b" }.count == 45)
}

@Test func anEventInTheMiddleOfAnInterruptionKeepsTheRouteBlocked() {
    var controller = CueController(plan: plan())
    #expect(controller.handle(.interruptionBegan) == [.stopCues(.interrupted)])
    #expect(controller.handle(.routeChanged) == [.stopCues(.routeChanged)])
    #expect(controller.handle(.interruptionEnded) == [])
    #expect(controller.sleep(from: 0, to: 2_000).isEmpty)
}
