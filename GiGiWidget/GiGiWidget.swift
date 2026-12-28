import SwiftUI
import WidgetKit

@main
struct GiGiWidgetBundle: WidgetBundle {
    var body: some Widget { GiGiWidget() }
}

struct GiGiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GiGiWidget", provider: Provider()) { entry in
            GiGiWidgetView(entry: entry)
        }
        .configurationDisplayName("Today in GiGi")
        .description("Your next task, today's progress and your streak.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium])
    }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot

    var day: WidgetSnapshot.Day { snapshot.day(at: date) }
    var items: [WidgetSnapshot.Item] { snapshot.items(at: date) }
    var next: WidgetSnapshot.Item? { items.first }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? .sample : Entry(date: .now, snapshot: .load()))
    }

    /// The view changes when a task starts, when one ends, and at midnight. The entries cover a week, so also
    /// read the shared data again every hour in case iOS skipped an update the app asked for. More often would eat into iOS's daily limit.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let now = Date.now
        let entries = ([now] + snapshot.changes(after: now).prefix(40)).map { Entry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(60 * 60))))
    }
}

extension Entry {
    /// Shown in the widget gallery.
    static var sample: Entry {
        let now = Date.now
        func session(_ title: String, _ hours: Double) -> WidgetSnapshot.Session {
            let start = Calendar.current.dateInterval(of: .hour, for: now)!.start.addingTimeInterval(hours * 3600)
            return .init(title: title, start: start, end: start.addingTimeInterval(1800))
        }
        return Entry(date: now, snapshot: WidgetSnapshot(
            sessions: [session(String(localized: "Send invoice"), 1),
                       session(String(localized: "Call the bank"), 2),
                       session(String(localized: "Plan the week"), 3)],
            days: [.init(start: Calendar.current.startOfDay(for: now), done: 2, remaining: 3, streak: 4)],
            showNames: true
        ))
    }
}
