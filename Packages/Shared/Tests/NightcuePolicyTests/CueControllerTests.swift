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
            == [.stopCues(.stirring), .stopCues(.windowEnded), .lowerCeiling(byDecibels: 3)])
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

@Test func stirringAfterTheLastCueOfTheNightStillLowersTheCeilingOnce() {
    var controller = CueController(plan: plan(maxCueTime: 10))
    _ = controller.sleep(from: 0, to: 915)
    let lowered: [CueAction] = [.stopCues(.stirring), .lowerCeiling(byDecibels: 3)]
    #expect(controller.handle(estimate(920, stirring: true)) == lowered)
    #expect(controller.handle(estimate(925, stirring: true)) == [.stopCues(.stirring)])
}

@Test func stirringJustAfterARouteChangeLowersTheCeiling() {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(.routeChanged)
    #expect(
        controller.handle(estimate(1_000, stirring: true))
            == [.stopCues(.stirring), .lowerCeiling(byDecibels: 3)])
}

@Test func stirringDuringAnInterruptionDoesNotReplaceTheWaitAfterIt() {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(.interruptionBegan)
    _ = controller.handle(estimate(1_000, stirring: true))
    _ = controller.sleep(from: 1_005, to: 1_200)
    _ = controller.handle(.interruptionEnded)
    #expect(controller.sleep(from: 1_200, to: 1_600).first?.time == 1_500)
}

@Test func aSecondInterruptionStartsTheWaitAgain() {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(.interruptionBegan)
    _ = controller.handle(.interruptionEnded)
    _ = controller.handle(.interruptionBegan)
    #expect(controller.sleep(from: 1_000, to: 1_400).isEmpty)
    _ = controller.handle(.interruptionEnded)
    #expect(controller.sleep(from: 1_400, to: 1_800).first?.time == 1_700)
}

@Test func anInterruptionThatEndsAfterTheClockWentBackKeepsTheLongerWait() {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(estimate(1_000, stirring: true))
    _ = controller.handle(.interruptionBegan)
    _ = controller.handle(.interruptionEnded)
    #expect(controller.sleep(from: 905, to: 1_400).first?.time == 1_300)
}

@Test(arguments: [Double.nan, .infinity, -.infinity])
func stirringWithoutAUsableTimeWaitsFromTheNextEstimate(time: TimeInterval) {
    var controller = CueController(plan: plan(window: 900...(.infinity)))
    _ = controller.sleep(from: 0, to: 1_000)
    let answer = controller.handle(estimate(time, stirring: true))
    #expect(answer.first == .stopCues(.stirring))
    #expect(controller.sleep(from: 1_005, to: 1_400).first?.time == 1_305)
}

@Test func aLostSignalCostsFiveMinutesOnlyAfterADisturbance() {
    for (isDisturbed, next) in [(false, 1_745.0), (true, 1_805)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        _ = controller.handle(estimate(1_000, stirring: isDisturbed))
        // Long enough for the wait itself to be over.
        _ = controller.sleep(from: 1_005, to: 1_500)
        _ = controller.handle(estimate(1_500, signalOK: false))
        #expect(controller.sleep(from: 1_505, to: 1_900).first?.time == next)
    }
}

@Test func aRepeatedTimeDoesNotRestartTheFourMinutes() {
    var controller = CueController(plan: plan(window: 0...10_800))
    _ = controller.sleep(from: 0, to: 105)
    _ = controller.handle(estimate(100))
    #expect(controller.sleep(from: 105, to: 300).first?.time == 240)
}

@Test(arguments: [(1.0, false), (.nan, true)])
func anUnusableEstimateAtARepeatedTimeEndsTheRun(pDeep: Double, signalOK: Bool) {
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 1_000)
    _ = controller.handle(estimate(995, pDeep: pDeep, signalOK: signalOK))
    #expect(controller.sleep(from: 1_000, to: 1_300).first?.time == 1_240)
}

@Test func aStepOfUpToAMinuteIsObservedAndALongerOneIsNot() {
    // The last cue is at 990 and the last estimate at 995, so 5 s are observed before the step.
    for (step, lowers) in [(55.0, true), (56, false), (60, false), (61, true)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        let answer = controller.handle(estimate(995 + step, stirring: true))
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "a step of \(step) s")
    }
}

@Test func timeWithoutASignalIsObservedToo() {
    for (end, lowers) in [(1_050.0, true), (1_055, false)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        for time in stride(from: 1_000, to: end, by: 5) {
            _ = controller.handle(estimate(time, signalOK: false))
        }
        let answer = controller.handle(estimate(end, stirring: true))
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(end) s")
    }
}

@Test func everyCueStartsTheObservedMinuteAgain() {
    // Far more than a minute of cues, then stirring: only the last cue counts.
    var controller = CueController(plan: plan())
    _ = controller.sleep(from: 0, to: 2_000)
    #expect(
        controller.handle(estimate(2_000, stirring: true)).contains(.lowerCeiling(byDecibels: 3)))
    _ = controller.sleep(from: 2_005, to: 3_000)
    #expect(
        controller.handle(estimate(3_000, stirring: true)).contains(.lowerCeiling(byDecibels: 3)))
}

@Test func aStepFromALateEstimateCountsOnlyBeyondTheLatestTime() {
    // The last cue is at 990. The step from 970 to 1,020 adds only the 25 s after 995.
    for (end, lowers) in [(1_050.0, true), (1_055, false)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        for time in [970.0, 1_020] { _ = controller.handle(estimate(time, pDeep: 0)) }
        for time in stride(from: 1_025, to: end, by: 5) {
            _ = controller.handle(estimate(time, pDeep: 0))
        }
        let answer = controller.handle(estimate(end, stirring: true))
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(end) s")
    }
}

@Test(arguments: [Double.nan, .infinity, -.infinity])
func aTimeThatIsNotFiniteDoesNotStopTheCount(time: TimeInterval) {
    // The last cue is at 990. The steps to and from the unusable time are lost: 995 to 1,005.
    for (end, lowers) in [(1_060.0, true), (1_065, false)] {
        var controller = CueController(plan: plan())
        _ = controller.sleep(from: 0, to: 1_000)
        _ = controller.handle(estimate(time, pDeep: 0))
        for time in stride(from: 1_005, to: end, by: 5) {
            _ = controller.handle(estimate(time, pDeep: 0))
        }
        let answer = controller.handle(estimate(end, stirring: true))
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(end) s")
    }
}
