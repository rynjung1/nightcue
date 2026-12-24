import Foundation
import Synchronization
import Testing

@testable import Nightcue

// Task 12c. iOS ends an app that doesn't give its extra time back, so every request is ended exactly once.

/// Stands for iOS: it hands out numbers, and can say that the time runs out.
private final class System: Sendable {
    private struct State {
        var next = 1
        var expired: [Int: @Sendable () -> Void] = [:]
        var ended: [Int] = []
        var refuses = false
        var expiresAtOnce = false
    }
    private let state = Mutex(State())

    var ended: [Int] { state.withLock { $0.ended } }
    var asked: Int { state.withLock { $0.next - 1 } }
    func refuse() { state.withLock { $0.refuses = true } }
    func expireAtOnce() { state.withLock { $0.expiresAtOnce = true } }
    func expire(_ id: Int) { state.withLock { $0.expired[id] }?() }

    var extraTime: ExtraTime {
        ExtraTime(
            begin: { expired in
                let (id, isOver) = self.state.withLock { state -> (Int?, Bool) in
                    guard !state.refuses else { return (nil, false) }
                    defer { state.next += 1 }
                    state.expired[state.next] = expired
                    return (state.next, state.expiresAtOnce)
                }
                if isOver { expired() }
                return id
            },
            end: { id in self.state.withLock { $0.ended.append(id) } })
    }
}

@Suite struct ExtraTimeInTheAppTests {
    @Test func theTimeIsGivenBackOnce() {
        let system = System()
        let giveBack = system.extraTime.ask()
        #expect(system.asked == 1 && system.ended.isEmpty)
        giveBack()
        giveBack()
        system.expire(1)
        #expect(system.ended == [1])
    }

    /// The store may still be saving, or never answer.
    @Test func timeThatRunsOutIsGivenBackAtOnce() {
        let system = System()
        let giveBack = system.extraTime.ask()
        system.expire(1)
        #expect(system.ended == [1])
        giveBack()
        system.expire(1)
        #expect(system.ended == [1])
    }

    /// iOS may say so before the app knows the number of its request.
    @Test func timeThatRunsOutWhileAskingIsGivenBack() {
        let system = System()
        system.expireAtOnce()
        let giveBack = system.extraTime.ask()
        #expect(system.ended == [1])
        giveBack()
        #expect(system.ended == [1])
    }

    @Test func withoutExtraTimeThereIsNothingToGiveBack() {
        let system = System()
        system.refuse()
        system.extraTime.ask()()
        #expect(system.ended.isEmpty)
    }

    /// A night can end while the last one still saves.
    @Test func twoRequestsDontMixUp() {
        let system = System()
        let extraTime = system.extraTime
        let first = extraTime.ask()
        let second = extraTime.ask()
        second()
        #expect(system.ended == [2])
        first()
        #expect(system.ended == [2, 1])
    }

    @Test(.timeLimit(.minutes(1))) func bothAtTheSameMomentGiveItBackOnce() async {
        for _ in 0..<500 {
            let system = System()
            let giveBack = system.extraTime.ask()
            await withTaskGroup(of: Void.self) { group in
                group.addTask { giveBack() }
                group.addTask { system.expire(1) }
            }
            #expect(system.ended == [1])
        }
    }
}
