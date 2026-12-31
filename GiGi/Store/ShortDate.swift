import Foundation

extension DateFormatter {
    /// English keeps `format` as written. Other languages get the same parts in their own order,
    /// so "MMM d" gives "Dec 31" in English and "31 Δεκ" in Greek.
    static func parts(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        if Locale.current.language.languageCode == .english { f.dateFormat = format }
        else { f.setLocalizedDateFormatFromTemplate(format) }
        return f
    }
}
