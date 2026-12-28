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

    struct Item: Equatable {
        let session: Session
        let isLapsed: Bool
    }

    /// Every open session, today's first: under way or coming up, then lapsed, then later days.
    func items(at date: Date) -> [Item] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: date))!
        let open = sessions
            .map { s in Item(session: Self.rolled(s, to: date), isLapsed: Self.rolled(s, to: date).end <= date) }
            .sorted { $0.session.start < $1.session.start }
        let today = open.filter { $0.session.start < tomorrow }
        return today.filter { !$0.isLapsed } + today.filter(\.isLapsed) + open.filter { $0.session.start >= tomorrow }
    }

    /// When what's shown changes: a session starts or ends, on its own day or once rolled to a later one, or a day begins.
    func changes(after date: Date) -> [Date] {
        var dates = Set(days.map(\.start))
        for s in sessions {
            dates.formUnion([s.start, s.end])
            for day in days where day.start > s.start {
                let r = Self.rolled(s, to: day.start)
                dates.formUnion([r.start, r.end])
            }
        }
        return dates.filter { $0 > date }.sorted()
    }

    /// The app moves an unfinished session to the same time today when it's next opened. Until then, do the same here.
    private static func rolled(_ s: Session, to date: Date) -> Session {
        let cal = Calendar.current
        let late = cal.dateComponents([.day], from: cal.startOfDay(for: s.start), to: cal.startOfDay(for: date)).day ?? 0
        // One that ran past midnight ended today: it's under way or just lapsed, not due again tonight.
        guard late > 0, s.end < cal.startOfDay(for: date), let start = cal.date(byAdding: .day, value: late, to: s.start) else { return s }
        return Session(title: s.title, start: start, end: start.addingTimeInterval(s.end.timeIntervalSince(s.start)))
    }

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
