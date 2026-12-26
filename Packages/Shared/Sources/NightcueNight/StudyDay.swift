import Foundation

/// The day that a night is planned from: 04:00 to 04:00, so that studying past midnight still counts.
struct StudyDay {
    /// 04:00 of the day it begins on.
    let start: Date
    /// 04:00 of the next day, which belongs to that one. The day lasts 23 or 25 hours when the clocks change.
    let end: Date
    /// The one date that stands for this night: 18:00 of the day it begins on, or what an earlier sleep of the
    /// day has, which after a flight can be another time.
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

    /// The study day whose sessions a sleep is planned from: the one it was first planned from, if that is
    /// remembered. The sleep's `night` can't always tell, as it may come from a nap in another time zone.
    ///
    /// Otherwise it is the day around `night`. After a flight that isn't 18:00 any more, and the day keeps the
    /// hours of the place that `night` is from: an hour off if the clocks changed there that night.
    init(of sleep: SleepStart, calendar: Calendar) {
        night = sleep.night
        let here = StudyDay(containing: sleep.night, calendar: calendar)
        if let dayStart = sleep.dayStart, let dayEnd = sleep.dayEnd, dayStart < dayEnd {
            start = dayStart
            end = dayEnd
        } else if here.night == sleep.night {
            start = here.start
            end = here.end
        } else {
            start = sleep.night - 14 * 3_600
            end = sleep.night + 10 * 3_600
        }
    }

    /// The study day of a record, if nothing but its `plan.night` is known.
    init(ofNight night: Date, calendar: Calendar) {
        self.init(of: SleepStart(night: night, start: night), calendar: calendar)
    }

    /// Whether `time` lies in this day. False if it isn't a number.
    func contains(_ time: Date) -> Bool {
        time >= start && time < end
    }
}
