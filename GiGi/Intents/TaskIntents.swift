import AppIntents
import Foundation

// These read out or change existing tasks, so unlike Add Task they need the phone unlocked.

private func spokenTime(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

private func spokenDay(_ date: Date) -> String {
    let cal = Calendar.current
    if cal.isDateInToday(date) { return String(localized: "today") }
    if cal.isDateInTomorrow(date) { return String(localized: "tomorrow") }
    return date.formatted(.dateTime.weekday(.wide).month(.wide).day())
}

/// Reads at most five names, then says how many are left.
private func spokenList(_ items: [String]) -> String {
    let shown = Array(items.prefix(5))
    let rest = items.count - shown.count
    return (rest > 0 ? shown + [String(localized: "\(rest) more")] : shown).formatted(.list(type: .and))
}

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Task"
    static var description = IntentDescription("Mark a GiGi task as done", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Task", requestValueDialog: IntentDialog("Which task did you finish?"))
    var task: TaskEntity

    static var parameterSummary: some ParameterSummary { Summary("Complete \(\.$task)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        store.completeTask(task.id)
        store.celebration = nil
        store.finishIntent()
        let left = store.dayProgress.remaining
        if left == 0 { return .result(dialog: "Done: \(task.title). Nothing left for today.") }
        return .result(dialog: "Done: \(task.title). Left for today: \(left).")
    }
}

struct ScheduleTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Schedule Task"
    static var description = IntentDescription("Book time for a GiGi task", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Task", requestValueDialog: IntentDialog("Which task?"))
    var task: TaskEntity

    @Parameter(title: "When", requestValueDialog: IntentDialog("What day and time?"))
    var when: Date

    static var parameterSummary: some ParameterSummary { Summary("Schedule \(\.$task) for \(\.$when)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        guard let booking = store.schedule(task.id, at: when) else {
            throw $when.needsValueError("That time has passed. What day and time?")
        }
        store.finishIntent()
        let day = spokenDay(booking.start), time = spokenTime(booking.start)
        if let clash = booking.conflict {
            return .result(dialog: "Booked \(task.title) for \(day) at \(time). It overlaps with \(clash.title).")
        }
        return .result(dialog: "Booked \(task.title) for \(day) at \(time).")
    }
}

struct TodayTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Tasks"
    static var description = IntentDescription("Hear what's booked today", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        let today = store.todaysScheduledTasks
        guard !today.isEmpty else {
            let open = store.unscheduledTasks.count
            return .result(dialog: open == 0
                ? "Nothing is booked today."
                : "Nothing is booked today. Unscheduled tasks: \(open).")
        }
        let items = today.map { t in
            store.startDate(of: t).map { String(localized: "\(t.title) at \(spokenTime($0))") } ?? t.title
        }
        return .result(dialog: "Today: \(spokenList(items)).")
    }
}

struct NextTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Task"
    static var description = IntentDescription("Hear what's coming up next", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        let next = (store.scheduledTasks + store.lapsedTasks)
            .compactMap { t in store.startDate(of: t).map { (task: t, start: $0) } }
            .filter { $0.start > Env.now }
            .min { $0.start < $1.start }
        guard let next else { return .result(dialog: "Nothing is coming up.") }
        return .result(dialog: "Next is \(next.task.title), \(spokenDay(next.start)) at \(spokenTime(next.start)).")
    }
}

struct OverdueTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Overdue Tasks"
    static var description = IntentDescription("Hear lapsed tasks and follow-ups that are due", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        let late = store.lapsedTasks + store.waitingTasks.filter { store.isFollowUpDue($0) }
        guard !late.isEmpty else { return .result(dialog: "Nothing is overdue.") }
        return .result(dialog: "Overdue: \(spokenList(late.map(\.title))).")
    }
}

struct ProgressIntent: AppIntent {
    static var title: LocalizedStringResource = "My Progress"
    static var description = IntentDescription("Hear today's progress, your streak and your stars", categoryName: "Tasks")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.forIntent()
        let p = store.dayProgress
        return .result(dialog: "Done today: \(p.done). Left today: \(p.remaining). Streak in days: \(store.streakDays). Stars: \(store.totalStars).")
    }
}
