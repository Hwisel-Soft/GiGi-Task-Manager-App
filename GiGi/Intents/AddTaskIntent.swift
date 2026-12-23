import AppIntents
import Foundation

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Task"
    static var description = IntentDescription("Add a new task to GiGi", categoryName: "Tasks")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Task Title", description: "What's the task?",
               requestValueDialog: IntentDialog("What's the task?"))
    var taskTitle: String

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$taskTitle)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw $taskTitle.needsValueError("What's the task?") }
        let store = AppStore.forIntent()
        store.quickAdd(title: title)
        store.finishIntent()
        return .result(dialog: "Added \(title) to GiGi.")
    }
}
