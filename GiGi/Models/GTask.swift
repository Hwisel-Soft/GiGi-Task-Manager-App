import Foundation

enum Priority: String, Codable, CaseIterable {
    case high, medium, low
    var label: String {
        switch self {
        case .high: String(localized: "High")
        case .medium: String(localized: "Medium")
        case .low: String(localized: "Low")
        }
    }
}

enum TaskState: String, Codable {
    case unscheduled, booked, waiting, completed, deleted
}

struct GTask: Identifiable, Codable, Equatable {
    var id: Int
    var title: String
    var priority: Priority
    var state: TaskState
    var age: Int
    var category: String
    var notes: String
    var motivation: String?  // "why" this task matters — boosts follow-through on hard tasks
    var deadline: String?
    var startTime: String?
    var endTime: String?
    var period: String?
    var waitingOn: String?
    var waitingNote: String?
    var followUpDate: String?
    var waitingDays: Int
    var waitingSince: String?   // ISO8601 date task entered waiting state
    var completedTime: String?
    var completedAt: Double?         // seconds since 1970; missing on tasks finished before 1.0.2
    var completedDateLabel: String?  // ISO8601 date task was completed
    var deletedDateLabel: String?    // ISO8601 date task was deleted
    var duration: String?
    var calendarEventId: String?
    var bookedDate: String?   // ISO8601 date "2026-09-01" for EventKit reconstruction
    var createdDate: String?  // ISO8601 date task was first added
    var autoRolled: Bool?    // true when system rolled forward past a missed date
    var carriedDays: Int?    // days its session has been moved on unfinished; counted since 1.0.2
    var modifiedAt: Double?  // when the user last changed it (seconds since 1970); decides which device's copy wins
}
