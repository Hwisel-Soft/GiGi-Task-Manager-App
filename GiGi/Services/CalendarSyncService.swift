import EventKit
import Foundation

final class CalendarSyncService {

    private let ekStore = EKEventStore()
    private let gigiTitle = "GiGi Tasks"

    // MARK: - Access

    var isAuthorized: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var canAsk: Bool { EKEventStore.authorizationStatus(for: .event) == .notDetermined }

    var isDenied: Bool { [.denied, .restricted, .writeOnly].contains(EKEventStore.authorizationStatus(for: .event)) }

    var gigiCalendarName: String { gigiTitle }

    func requestAccess() async -> Bool {
        do {
            return try await ekStore.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    // MARK: - GiGi Calendar

    private var gigiCalendar: EKCalendar? {
        if let cal = ekStore.calendars(for: .event).first(where: { $0.title == gigiTitle }) {
            return cal
        }
        guard isAuthorized else { return nil }
        let source = ekStore.defaultCalendarForNewEvents?.source
                  ?? ekStore.sources.first(where: { $0.sourceType == .local })
        guard let source else { return nil }
        let cal = EKCalendar(for: .event, eventStore: ekStore)
        cal.title = gigiTitle
        cal.source = source
        do {
            try ekStore.saveCalendar(cal, commit: true)
            return cal
        } catch {
            return nil
        }
    }

    // MARK: - Write

    func createEvent(title: String, notes: String, startDate: Date, durationMins: Int) -> String? {
        guard isAuthorized, let calendar = gigiCalendar else { return nil }
        let event = EKEvent(eventStore: ekStore)
        event.title = title
        event.notes = notes.isEmpty ? nil : notes
        event.startDate = startDate
        event.endDate = startDate.addingTimeInterval(Double(durationMins) * 60)
        event.calendar = calendar
        do {
            try ekStore.save(event, span: .thisEvent, commit: true)
            return event.eventIdentifier
        } catch {
            return nil
        }
    }

    /// An event's ID only works on the device that made it. For one made elsewhere, look in the GiGi calendar
    /// for the same title and start.
    private func findEvent(id: String?, title: String, start: Date) -> EKEvent? {
        guard isAuthorized else { return nil }
        if let id, let event = ekStore.event(withIdentifier: id) { return event }
        let ours = ekStore.calendars(for: .event).filter { $0.title == gigiTitle }
        guard !ours.isEmpty else { return nil }
        let pred = ekStore.predicateForEvents(withStart: start, end: start.addingTimeInterval(60), calendars: ours)
        return ekStore.events(matching: pred).first { $0.title == title && $0.startDate == start }
    }

    func deleteEvent(id: String?, title: String, start: Date) {
        guard let event = findEvent(id: id, title: title, start: start) else { return }
        try? ekStore.remove(event, span: .thisEvent, commit: true)
    }

    func moveEvent(id: String?, title: String, from start: Date, to newStart: Date) {
        guard let event = findEvent(id: id, title: title, start: start) else { return }
        let length = event.endDate.timeIntervalSince(event.startDate)
        event.startDate = newStart
        event.endDate = newStart.addingTimeInterval(length)
        try? ekStore.save(event, span: .thisEvent, commit: true)
    }

    func renameEvent(id: String, to title: String) {
        guard isAuthorized, let event = ekStore.event(withIdentifier: id), event.title != title else { return }
        event.title = title
        try? ekStore.save(event, span: .thisEvent, commit: true)
    }

    // MARK: - Conflict Detection

    func externalEventsConflicting(start: Date, end: Date) -> [EKEvent] {
        guard isAuthorized else { return [] }
        let external = ekStore.calendars(for: .event).filter { $0.title != gigiTitle }
        guard !external.isEmpty else { return [] }
        let pred = ekStore.predicateForEvents(withStart: start, end: end, calendars: external)
        return ekStore.events(matching: pred).filter { !$0.isAllDay }
    }
}
