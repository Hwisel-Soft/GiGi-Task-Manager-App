import AppIntents

// Siri only matches these phrases, and every phrase must contain the app name. A free-text title can't be
// part of a phrase, so Siri asks for it.
struct GiGiShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .blue

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task to \(.applicationName)",
                "Add task to \(.applicationName)",
                "Add a task in \(.applicationName)",
                "Add task in \(.applicationName)",
                "Add a new task to \(.applicationName)",
                "Add something to \(.applicationName)",
                "New task in \(.applicationName)",
                "New \(.applicationName) task",
                "Create a task in \(.applicationName)",
                "Create task in \(.applicationName)"
            ],
            shortTitle: "Add Task",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: [
                "Complete a task in \(.applicationName)",
                "Finish a task in \(.applicationName)",
                "I finished a task in \(.applicationName)",
                "Complete \(\.$task) in \(.applicationName)",
                "Mark \(\.$task) done in \(.applicationName)"
            ],
            shortTitle: "Complete Task",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: ScheduleTaskIntent(),
            phrases: [
                "Schedule a task in \(.applicationName)",
                "Book a task in \(.applicationName)",
                "Schedule \(\.$task) in \(.applicationName)"
            ],
            shortTitle: "Schedule Task",
            systemImageName: "calendar.badge.plus"
        )
        AppShortcut(
            intent: TodayTasksIntent(),
            phrases: [
                "What's on \(.applicationName) today",
                "What's in \(.applicationName) today",
                "What are my tasks in \(.applicationName)",
                "Show my tasks in \(.applicationName)"
            ],
            shortTitle: "Today's Tasks",
            systemImageName: "list.bullet"
        )
        AppShortcut(
            intent: NextTaskIntent(),
            phrases: [
                "What's next in \(.applicationName)",
                "What's my next task in \(.applicationName)"
            ],
            shortTitle: "Next Task",
            systemImageName: "arrow.right.circle"
        )
        AppShortcut(
            intent: OverdueTasksIntent(),
            phrases: [
                "What's overdue in \(.applicationName)",
                "What did I miss in \(.applicationName)"
            ],
            shortTitle: "Overdue Tasks",
            systemImageName: "exclamationmark.circle"
        )
        AppShortcut(
            intent: ProgressIntent(),
            phrases: [
                "How am I doing in \(.applicationName)",
                "What's my streak in \(.applicationName)"
            ],
            shortTitle: "My Progress",
            systemImageName: "flame"
        )
    }
}
