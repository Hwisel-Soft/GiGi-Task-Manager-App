import Foundation
#if os(iOS)
import WidgetKit
#endif

extension AppStore {
    var widgetSnapshot: WidgetSnapshot {
        let sessions = tasks
            .filter { $0.state == .booked && $0.endTime != nil }
            .compactMap { t -> WidgetSnapshot.Session? in
                guard let start = startDate(of: t) else { return nil }
                let mins = endTimeMinutes(t) - timeToMinutes(t.startTime, t.period)
                return .init(title: t.title, start: start, end: start.addingTimeInterval(Double(mins) * 60))
            }
            .sorted { $0.start < $1.start }

        let today = CalDay.today
        let days = (0..<7).map { offset -> WidgetSnapshot.Day in
            let day = CalDay.date(today + offset)
            let streak = streakDays(asOf: day)
            if offset == 0 {
                let p = dayProgress
                return .init(start: day, done: p.done, remaining: p.remaining, streak: streak)
            }
            // Unfinished tasks roll forward, so a later day also holds everything booked before it.
            let iso = CalDay.iso(today + offset)
            let open = tasks.filter {
                switch $0.state {
                case .booked: return ($0.bookedDate ?? "") <= iso
                case .waiting: return $0.followUpDate.map { $0 <= iso } ?? false
                default: return false
                }
            }
            return .init(start: day, done: 0, remaining: open.count, streak: streak)
        }
        return WidgetSnapshot(sessions: sessions, days: days, showNames: widgetShowsNames)
    }

    /// `force` redraws the widget even if nothing changed, in case iOS skipped an earlier update.
    func updateWidget(force: Bool = false) {
        #if os(iOS)
        if widgetSnapshot.store() || force { WidgetCenter.shared.reloadAllTimelines() }
        #endif
    }
}
