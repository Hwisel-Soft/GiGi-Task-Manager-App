import Foundation

/// 12-hour times, such as "5:30 PM". Built by hand because a DateFormatter switches to 24-hour when the
/// device is set that way. Compiled into both the app and the widget.
enum ClockTime {
    static func label(_ minutes: Int) -> String { "\(digits(minutes)) \(period(minutes))" }

    static func label(_ date: Date) -> String { label(minutes(date)) }

    private static func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// "5:30 – 6:00 PM", or "11:30 AM – 12:30 PM" when the two halves of the day differ.
    static func range(_ start: Int, _ end: Int, separator: String = " – ") -> String {
        (period(start) == period(end) ? digits(start) : label(start)) + separator + label(end)
    }

    static func range(_ start: Date, _ end: Date) -> String { range(minutes(start), minutes(end)) }

    static func hour(_ hour24: Int) -> Int { hour24 % 12 == 0 ? 12 : hour24 % 12 }

    static func period(_ minutes: Int) -> String {
        minutes / 60 % 24 < 12 ? Calendar.current.amSymbol : Calendar.current.pmSymbol
    }

    private static func digits(_ minutes: Int) -> String {
        String(format: "%d:%02d", hour(minutes / 60), minutes % 60)
    }
}
