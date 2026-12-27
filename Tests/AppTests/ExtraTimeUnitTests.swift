import Foundation
import Synchronization
import Testing
import UIKit

@testable import Nightcue

/// What iOS was asked, and what it was given back.
private final class Calls: Sendable {
    let begun = Mutex<[Int?]>([])
    let ended = Mutex<[Int]>([])
}

/// The real calls, as the coordinator makes them: not on the main thread.
@Test(.timeLimit(.minutes(1))) func iOSGrantsExtraTimeAndGetsItBack() async {
    let real = await ExtraTime(UIApplication.shared)
    let calls = Calls()
    let extraTime = ExtraTime(
        begin: { expired in
            let id = real.begin(expired)
            calls.begun.withLock { $0.append(id) }
            return id
        },
        end: { id in
            calls.ended.withLock { $0.append(id) }
            real.end(id)
        })
    await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
            #expect(!Thread.isMainThread)
            let giveBack = extraTime.ask()
            #expect(calls.ended.withLock { $0 }.isEmpty)
            giveBack()
            giveBack()
            continuation.resume()
        }
    }
    let begun = calls.begun.withLock { $0 }
    #expect(begun.count == 1 && begun.first != .some(nil), "iOS refused")
    #expect(calls.ended.withLock { $0 } == begun.compactMap { $0 })
}
