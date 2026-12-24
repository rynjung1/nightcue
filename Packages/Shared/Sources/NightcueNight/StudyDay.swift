import Foundation

/// The day that a night is planned from: 04:00 to 04:00, so that studying past midnight still counts.
struct StudyDay {
    /// 04:00 of the day it begins on.
    let start: Date
    /// 04:00 of the next day, which belongs to that one. The day lasts 23 or 25 hours when the clocks change.
    let end: Date
    /// 18:00 of the day it begins on: the one date that stands for this night.
    let night: Date

    /// The study day that `time` lies in.
    init(containing time: Date, calendar: Calendar) {
        func at(_ hour: Int, _ day: Date) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
                ?? day + Double(hour) * 3_600
        }
        func move(_ day: Date, by days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: day) ?? day + Double(days) * 86_400
        }
        var day = calendar.startOfDay(for: time)
        if at(4, day) > time { day = move(day, by: -1) }
        start = at(4, day)
        end = at(4, move(day, by: 1))
        night = at(18, day)
    }

    /// The study day that a sleep began in, from its `night`. After a flight that isn't 18:00 any more, and the
    /// day keeps the hours of the place where it began: an hour off if the clocks changed there that night.
    init(night: Date, calendar: Calendar) {
        let here = StudyDay(containing: night, calendar: calendar)
        let isHere = here.night == night
        start = isHere ? here.start : night - 14 * 3_600
        end = isHere ? here.end : night + 10 * 3_600
        self.night = night
    }

    /// Whether `time` lies in this day. False if it isn't a number.
    func contains(_ time: Date) -> Bool {
        time >= start && time < end
    }
}
