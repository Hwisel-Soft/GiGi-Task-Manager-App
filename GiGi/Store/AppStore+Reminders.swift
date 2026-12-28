import Foundation

/// Every notification GiGi sends, worked out from the tasks and settings.
extension AppStore {
    private var cal: Calendar { .current }

    /// iOS keeps at most 64 waiting notifications, so the furthest ones wait for a later refresh.
    var reminders: [Reminder] {
        var list = Array((sessionReminders + followUpReminders).sorted { $0.date < $1.date }.prefix(44))
        if isProForReminders { list += morningReminders + weeklyReminders }
        return list
    }

    private var sessionReminders: [Reminder] {
        guard lapsedAlert else { return [] }
        return tasks.compactMap { t in
            guard t.state == .booked, let end = endDate(of: t), end > Env.now else { return nil }
            return Reminder(
                id: NotificationService.sessionEndId(t.id),
                title: String(format: String(localized: "Session ended — %@"), t.title),
                body: String(localized: "Did you finish it? Open GiGi to log your progress."),
                date: end, badge: tasksAlertCount + 1)
        }
    }

    private var followUpReminders: [Reminder] {
        tasks.compactMap { t in
            guard t.state == .waiting,
                  let day = t.followUpDate.flatMap({ ISO8601DateFormatter.localDate().date(from: $0) }),
                  let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day), fire > Env.now else { return nil }
            return Reminder(
                id: NotificationService.followUpId(t.id),
                title: String(format: String(localized: "Follow up: %@"), t.title),
                body: String(format: String(localized: "Time to check in with %@."), t.waitingOn ?? ""),
                date: fire)
        }
    }

    // MARK: Morning summary

    /// One per day for two weeks, each with that day's own numbers. A single repeating one kept
    /// whatever was true when GiGi was last open.
    private var morningReminders: [Reminder] {
        guard morningSummary else { return [] }
        return (0...14).compactMap { offset in
            let day = CalDay.today + offset
            guard let fire = cal.date(bySettingHour: morningHour, minute: morningMinute, second: 0, of: CalDay.date(day)),
                  fire > Env.now else { return nil }
            return Reminder(id: "gigi.morning.\(CalDay.iso(day))", title: String(localized: "Good morning from GiGi"),
                            body: morningBody(on: day), date: fire)
        }.prefix(14).map { $0 }
    }

    /// The next morning's text, for the preview in Settings.
    var nextMorningBody: String { morningReminders.first?.body ?? morningBody(on: CalDay.today) }

    private func morningBody(on day: Int) -> String {
        let iso = CalDay.iso(day)
        // Sessions still open from before that day will have been carried over by then.
        let due = tasks.filter { $0.state == .booked && ($0.bookedDate ?? iso) <= iso }
        let lapsed = due.filter { $0.autoRolled == true || ($0.bookedDate ?? iso) < iso }.count
        let scheduled = due.count - lapsed
        let unscheduled = unscheduledTasks.count
        let followUps = waitingTasks.filter { $0.followUpDate.map { $0 <= iso } ?? false }.count

        var parts: [String] = []
        if scheduled > 0 { parts.append(String(format: String(localized: "%lld scheduled"), scheduled)) }
        if lapsed > 0 { parts.append(String(format: String(localized: "%lld lapsed"), lapsed)) }
        if unscheduled > 0 { parts.append(String(format: String(localized: "%lld unscheduled"), unscheduled)) }
        if followUps > 0 { parts.append(followUps == 1
            ? String(format: String(localized: "%lld follow-up"), followUps)
            : String(format: String(localized: "%lld follow-ups"), followUps)) }
        var body = parts.isEmpty ? String(localized: "All clear for today!") : parts.joined(separator: " · ")
        // The "why" of that day's most important task that has one.
        let rank: [Priority: Int] = [.high: 0, .medium: 1, .low: 2]
        if let why = due.filter({ $0.motivation?.isEmpty == false })
            .min(by: { rank[$0.priority]! < rank[$1.priority]! })?.motivation {
            body += " — \(why)"
        }
        return body
    }

    // MARK: Weekly stats

    private var weeklyReminders: [Reminder] {
        guard weeklyStats else { return [] }
        var comps = DateComponents()
        comps.weekday = weeklyDay; comps.hour = weeklyHour; comps.minute = weeklyMinute
        var list: [Reminder] = [], from = Env.now
        for _ in 0..<4 {
            guard let fire = cal.nextDate(after: from, matching: comps, matchingPolicy: .nextTime) else { break }
            list.append(Reminder(id: "gigi.weekly.\(CalDay.iso(CalDay.index(of: fire)))",
                                 title: String(localized: "Your week in GiGi"),
                                 body: weeklyBody(endingOn: CalDay.index(of: fire)), date: fire))
            from = fire
        }
        return list
    }

    private func weeklyBody(endingOn last: Int) -> String {
        let week = CalDay.iso(last - 6)...CalDay.iso(last)
        let done = tasks.filter { $0.state == .completed && ($0.completedDateLabel.map(week.contains) ?? false) }
        let pending = tasks.filter { [.booked, .unscheduled, .waiting].contains($0.state) }.count
        let pendingText = pending == 0 ? "" : " " + (pending == 1
            ? String(format: String(localized: "%lld task still pending."), pending)
            : String(format: String(localized: "%lld tasks still pending."), pending))

        guard !done.isEmpty else { return String(localized: "No tasks completed this week.") + pendingText }

        let rate = String(format: "%.1f", Double(done.count) / 7.0)
        var body = done.count == 1
            ? String(format: String(localized: "%lld task completed \u{2014} %@/day avg."), done.count, rate)
            : String(format: String(localized: "%lld tasks completed \u{2014} %@/day avg."), done.count, rate)
        let byCategory = Dictionary(grouping: done.filter { !$0.category.isEmpty }, by: \.category).mapValues(\.count)
        if byCategory.count > 1, let top = byCategory.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) {
            body += " " + String(format: String(localized: "Top: %@."), top.key)
        }
        body += pendingText
        if let t = done.first(where: { $0.motivation?.isEmpty == false }), let why = t.motivation {
            body += " \"\(t.title)\" — \(why)"
        }
        return body
    }
}
