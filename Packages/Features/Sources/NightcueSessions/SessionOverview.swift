import Foundation
import NightcueCore

/// Which sessions count, which one is running, and which ones nobody knows the end of.
public struct SessionOverview: Equatable, Sendable {
    /// The sessions for a plan or a report, oldest first: those that start in the range, with a
    /// confirmed end and long enough. The subject may be a guess.
    public let usable: [StudySession]
    /// The sessions that Ryan has to give or confirm the end of, oldest first. One without any end is
    /// here also if it starts before the range, so that it can't be forgotten.
    public let needsEnd: [StudySession]
    /// The session that is going on now.
    public let running: StudySession?

    /// Sorts the sessions.
    ///
    /// - Parameters:
    ///   - sessions: In any order. Include every session without an end that starts before `to`.
    ///   - from: The beginning of the range, included.
    ///   - to: The end of the range, excluded.
    ///   - now: The time now.
    ///   - playing: The session whose loop is playing now.
    ///   - silent: The sessions known to run without sound since the app started this time.
    public init(
        of sessions: [StudySession], from: Date, to: Date, now: Date, playing: UUID?,
        silent: Set<UUID>
    ) {
        let from = from.timeIntervalSinceReferenceDate
        let to = to.timeIntervalSinceReferenceDate
        let sorted = sessions.sorted(by: StudySession.startsEarlier)
        let inRange = sorted.filter { $0.startSeconds >= from && $0.startSeconds < to }
        let withoutEnd = sorted.filter { $0.end == nil && $0.startSeconds < to }

        let running = withoutEnd.last {
            ($0.id == playing || silent.contains($0.id) || $0.app.isAwayFromPhone)
                && now.timeIntervalSince($0.start) < SessionRules.limit
        }
        self.running = running
        usable = inRange.filter {
            guard $0.endConfirmed, let length = $0.end?.timeIntervalSince($0.start) else {
                return false
            }
            return length.isFinite && length >= SessionRules.shortestThatCounts
        }
        let estimated = inRange.filter { $0.end != nil && !$0.endConfirmed }
        needsEnd = (estimated + withoutEnd.filter { $0.id != running?.id })
            .sorted(by: StudySession.startsEarlier)
    }
}
