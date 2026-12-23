import Foundation

/// What the widget shows. The app works it out and stores it in the App Group, so the widget has no task
/// logic of its own. It covers a week, because the widget must stay right on days the app isn't opened.
/// Compiled into both the app and the widget.
struct WidgetSnapshot: Codable, Equatable {
    struct Session: Codable, Equatable {
        let title: String
        let start: Date
        let end: Date
    }

    struct Day: Codable, Equatable {
        let start: Date
        let done: Int
        let remaining: Int
        let streak: Int

        var total: Int { done + remaining }
        var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    var sessions: [Session]   // booked, soonest first
    var days: [Day]           // today first
    var showNames: Bool

    static let empty = WidgetSnapshot(sessions: [], days: [], showNames: true)

    func day(at date: Date) -> Day {
        days.last { $0.start <= date } ?? Day(start: date, done: 0, remaining: 0, streak: 0)
    }

    /// Sessions under way or still to come.
    func upcoming(at date: Date) -> [Session] { sessions.filter { $0.end > date } }

    // MARK: Storage

    private static let key = "gigi.widgetSnapshot"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: "group.com.johnnassar.GiGi") }

    static func load() -> WidgetSnapshot {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) } ?? .empty
    }

    /// Returns false if nothing changed.
    func store() -> Bool {
        guard self != Self.load(), let data = try? JSONEncoder().encode(self) else { return false }
        Self.defaults?.set(data, forKey: Self.key)
        return true
    }
}
