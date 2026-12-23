import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Task 1: the four causes to stop.

@Test(arguments: [-600.0, 0, 1_000, 5_000, 11_000])
func everyCauseStopsAtAnyTimeAndWhenItRepeats(time: TimeInterval) {
    var night = NightRig(makePlan())
    night.sleep(from: -1_200, to: time)
    for later in [0.0, 1] {
        #expect(night.estimate(at: time + later, stirring: true).contains(.stopCues(.stirring)))
    }
    for later in [2.0, 3] {
        #expect(night.estimate(at: time + later, signalOK: false) == [.stopCues(.signalLost)])
    }
    let both = night.estimate(at: time + 4, stirring: true, signalOK: false)
    #expect(both.contains(.stopCues(.stirring)) && both.contains(.stopCues(.signalLost)))
    for later in [5.0, 6] {
        #expect(night.event(.interruptionBegan, at: time + later) == [.stopCues(.interrupted)])
    }
    #expect(night.event(.interruptionEnded, at: time + 7) == [])
    for later in [8.0, 9] {
        #expect(night.event(.routeChanged, at: time + later) == [.stopCues(.routeChanged)])
    }
}

@Test func aRouteChangeSilencesTheRestOfTheNight() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    night.event(.routeChanged, at: 1_000)
    // The earbuds come back, and a call begins and ends.
    night.event(.routeChanged, at: 1_100)
    night.event(.interruptionBegan, at: 1_200)
    night.event(.interruptionEnded, at: 1_300)
    night.sleep(from: 1_300, to: 11_400)
    #expect(night.cues(from: 1_000, to: 11_400) == 0)
}

@Test func anInterruptionThatNeverEndsKeepsTheNightSilent() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    night.event(.interruptionBegan, at: 1_000)
    night.sleep(from: 1_000, to: 11_400)
    #expect(night.cues(from: 1_000, to: 11_400) == 0)
}

@Test func cuesReturnAfterAnInterruptionEnds() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    night.event(.interruptionBegan, at: 1_000)
    night.sleep(from: 1_000, to: 1_060)
    night.event(.interruptionEnded, at: 1_060)
    night.sleep(from: 1_060, to: 2_500)
    #expect(night.cues(from: 1_060, to: 2_500) > 0)
}
