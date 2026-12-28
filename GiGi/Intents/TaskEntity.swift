import AppIntents
import Foundation

struct TaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Task"
    static var defaultQuery = TaskQuery()

    let id: Int
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    init(_ task: GTask) {
        id = task.id
        title = task.title
    }
}

struct TaskQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [Int]) async throws -> [TaskEntity] {
        AppStore.forIntent().openTasks.filter { identifiers.contains($0.id) }.map(TaskEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [TaskEntity] {
        AppStore.forIntent().openTasks
            .filter { $0.title.localizedCaseInsensitiveContains(string) }
            .map(TaskEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [TaskEntity] {
        AppStore.forIntent().openTasks.map(TaskEntity.init)
    }
}

extension AppStore {
    /// Everything not completed or deleted, most pressing first.
    var openTasks: [GTask] { lapsedTasks + scheduledTasks + unscheduledTasks + waitingTasks }

    func startDate(of task: GTask) -> Date? {
        guard task.startTime != nil, task.period != nil else { return nil }
        let day = task.bookedDate.flatMap { ISO8601DateFormatter.localDate().date(from: $0) } ?? Env.now
        let mins = timeToMinutes(task.startTime, task.period)
        return Calendar.current.date(bySettingHour: mins / 60, minute: mins % 60, second: 0, of: day)
    }
}
