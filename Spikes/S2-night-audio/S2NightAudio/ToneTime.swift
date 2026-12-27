import Foundation

/// The time on the clock at which the first tone of a night is due.
struct ToneTime: Equatable, Sendable {
    static let oneInTheMorning = ToneTime(hour: 1, minute: 0)
    static let shortestWait = 60.0
    static let longestWait = 11.0 * 3600

    var hour: Int
    var minute: Int

    /// The next moment after `date` at which the clock shows this time, or nil if it is not 1 minute to
    /// 11 hours ahead. Looks at every full minute, so it is also right when the clocks change: a time
    /// that is skipped doesn't come, and one that comes twice comes at the next of the two.
    func next(after date: Date, calendar: Calendar) -> Date? {
        let start = date.timeIntervalSinceReferenceDate
        var minutes = (start / 60).rounded(.down) + 1
        while minutes * 60 - start <= Self.longestWait {
            let candidate = Date(timeIntervalSinceReferenceDate: minutes * 60)
            let shown = calendar.dateComponents([.hour, .minute], from: candidate)
            if shown.hour == hour, shown.minute == minute {
                return minutes * 60 - start >= Self.shortestWait ? candidate : nil
            }
            minutes += 1
        }
        return nil
    }
}
