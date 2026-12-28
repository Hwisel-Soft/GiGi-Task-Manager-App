import Foundation

/// Whole days counted from Sunday 5 January 2020, so a day is a stable Int the calendar can page through.
enum CalDay {
    private static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }
    private static var epoch: Date { cal.date(from: DateComponents(year: 2020, month: 1, day: 5))! }

    static var today: Int { index(of: Env.now) }

    static func index(of date: Date) -> Int {
        cal.dateComponents([.day], from: epoch, to: cal.startOfDay(for: date)).day ?? 0
    }

    static func date(_ day: Int) -> Date {
        cal.startOfDay(for: cal.date(byAdding: .day, value: day, to: epoch)!)
    }

    /// 0 = Sunday … 6 = Saturday
    static func weekday(_ day: Int) -> Int { ((day % 7) + 7) % 7 }

    static func startOfWeek(_ day: Int) -> Int { day - weekday(day) }

    static func iso(_ day: Int) -> String { ISO8601DateFormatter.localDate().string(from: date(day)) }
}
