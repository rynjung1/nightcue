import Foundation
import Testing

@testable import S1Kit

private let start = Date(timeIntervalSinceReferenceDate: 0)

private func entry(_ seconds: Double, _ event: Event) -> Entry {
    Entry(time: start + seconds, event: event)
}

private func beat(_ seconds: Double, loop: Bool = true, open: Bool = true) -> Entry {
    entry(
        seconds,
        .beat(Beat(state: .background, protectedDataAvailable: open, loopRuns: loop)))
}

struct TableTests {
    @Test func equalBeatsBecomeTwoRows() {
        let trial = Trial(id: 1, entries: (0...600).map { beat(Double($0)) })
        #expect(trial.rows.map(\.seconds) == [0, 600])
        #expect(trial.longestGap == 1)
    }

    @Test func changedBeatIsShown() {
        let trial = Trial(id: 1, entries: [beat(0), beat(1, loop: false), beat(2, open: false)])
        #expect(trial.rows.count == 3)
    }

    @Test func threeSecondsIsNoGap() {
        let trial = Trial(id: 1, entries: [beat(0), beat(3)])
        #expect(!trial.rows.contains { $0.isGap })
    }

    @Test func longerThanThreeSecondsIsSuspended() throws {
        let trial = Trial(id: 1, entries: [beat(0), beat(3.1)])
        let gap = try #require(trial.rows.first { $0.isGap })
        #expect(gap.seconds == 0)
        #expect(gap.text == "suspended for 3.1 s")
    }

    @Test func gapComesBeforeTheEventThatEndsIt() {
        let entries = [beat(0), entry(20, .protectedDataOpened), beat(20.5)]
        let rows = Trial(id: 1, entries: entries).rows
        #expect(rows.map(\.isGap) == [false, true, false, false])
        #expect(rows[2].text == Event.protectedDataOpened.text)
    }

    @Test func newLaunchAfterAGapSaysSo() {
        let rows = Trial(id: 1, entries: [beat(0), entry(9, .launched)]).rows
        #expect(rows[1].isGap)
        #expect(rows[1].text.contains("started anew"))
    }

    @Test func newTrialCountsFromZeroAndShowsTheStateAgain() {
        let trials = Trial.all(from: [beat(0), beat(1), entry(1.5, .trialStarted), beat(2)])
        #expect(trials.map(\.id) == [1, 2])
        #expect(trials[1].rows.map(\.seconds) == [0, 0.5])
    }

    @Test func firstBeatOfANewProcessShowsEvenIfNothingChanged() {
        let rows = Trial(id: 1, entries: [beat(0), entry(1, .launched), beat(2)]).rows
        #expect(rows.map(\.seconds) == [0, 1, 2])
        #expect(rows[2].text == rows[0].text)
    }

    @Test func lastBeatStaysInOrder() {
        let rows = Trial(id: 1, entries: [beat(0), beat(1), entry(1.5, .interruptionEnded)]).rows
        #expect(rows.map(\.seconds) == [0, 1, 1.5])
    }

    @Test func noEventsNoTrials() {
        #expect(Trial.all(from: []).isEmpty)
    }
}
