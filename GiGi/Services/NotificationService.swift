import UserNotifications
import Foundation

/// A notification that should be waiting to be delivered.
struct Reminder: Equatable {
    let id: String
    let title: String
    let body: String
    let date: Date
    var badge: Int?
}

final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static func sessionEndId(_ taskId: Int) -> String { "gigi.session.\(taskId)" }
    static func followUpId(_ taskId: Int) -> String { "gigi.followup.\(taskId)" }

    private var center: UNUserNotificationCenter { .current() }

    override init() {
        super.init()
        center.delegate = self
    }

    // Show banners (and play sound) even when the app is in the foreground.
    // Without this, iOS silently drops all notifications while GiGi is active,
    // so the session-end alert never appears if the user doesn't background the app.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                 willPresent notification: UNNotification,
                                 withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func setBadge(_ count: Int) {
        center.setBadgeCount(count) { _ in }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Makes `reminders` the complete list of what's waiting. Anything else, such as a reminder for a task
    /// finished on another device, is dropped.
    func replaceAll(with reminders: [Reminder]) {
        center.removeAllPendingNotificationRequests()
        for r in reminders {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            if let badge = r.badge { content.badge = NSNumber(value: badge) }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: r.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
    }

    /// Clears a closed task's reminders at once, including any already in Notification Center.
    func cancelReminders(taskId: Int) {
        let ids = [Self.sessionEndId(taskId), Self.followUpId(taskId)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
