import XCTest
import UserNotifications
@testable import GiGi

/// Looks at what iOS has actually been asked to deliver.
@MainActor
final class ReminderTests: StoreTestCase {
    private let cal = Calendar.current
    private var tomorrow: Date { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))! }

    private func bookTomorrow(_ s: AppStore, _ id: Int, hour: Int, minute: Int = 0, _ duration: String = "30m") {
        s.openBookTime(for: id)
        s.bookForm.date = tomorrow; s.bookForm.hour24 = hour; s.bookForm.minute = minute; s.bookForm.duration = duration
        s.bookTask(id)
        s.flushPendingSave()
    }
    private func end(_ r: UNNotificationRequest?) -> Date? { (r?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }

    func testBookingRemindsAtTheEnd() async {
        let s = makeStore(), id = add(s, "x")
        bookTomorrow(s, id, hour: 10)
        let p = await pending()
        XCTAssertEqual(end(p["gigi.session.\(id)"]), cal.date(bySettingHour: 10, minute: 30, second: 0, of: tomorrow))
    }

    func testReminderForASessionEndingAtMidnight() async {
        let s = makeStore(), id = add(s, "late")
        bookTomorrow(s, id, hour: 23, "1h")
        let p = await pending()
        XCTAssertEqual(end(p["gigi.session.\(id)"]), cal.date(byAdding: .day, value: 1, to: tomorrow))
    }

    func testMovingToWaitingCancelsTheSessionReminder() async {
        let s = makeStore(), id = add(s, "x")
        bookTomorrow(s, id, hour: 10)
        s.waitForm.name = "Sam"; s.waitForm.followUpDate = CalDay.iso(CalDay.today + 2)
        s.moveToWaiting(id); s.flushPendingSave()
        let p = await pending()
        XCTAssertNil(p["gigi.session.\(id)"], "still asks 'did you finish it?' for a task that is waiting")
        XCTAssertNotNil(p["gigi.followup.\(id)"])
    }

    func testGotItBringsTheSessionReminderBack() async {
        let s = makeStore(), id = add(s, "x")
        bookTomorrow(s, id, hour: 10)
        s.moveToWaiting(id)
        s.unblockTask(id); s.flushPendingSave()
        let p = await pending()
        XCTAssertNotNil(p["gigi.session.\(id)"])
        XCTAssertNil(p["gigi.followup.\(id)"])
    }

    func testFinishingOrDeletingAWaitingTaskCancelsTheFollowUp() async {
        let s = makeStore(), a = add(s, "a"), b = add(s, "b")
        for id in [a, b] {
            s.waitForm.name = "Sam"; s.waitForm.followUpDate = CalDay.iso(CalDay.today + 2)
            s.moveToWaiting(id)
        }
        s.completeTask(a); s.deleteTask(b); s.flushPendingSave()
        let p = await pending()
        XCTAssertNil(p["gigi.followup.\(a)"], "a finished task still sends a follow-up")
        XCTAssertNil(p["gigi.followup.\(b)"], "a deleted task still sends a follow-up")
    }

    func testTaskFinishedOnAnotherDeviceStopsRemindingHere() async {
        let phone = Env.defaults
        let s = makeStore(), id = add(s, "x")
        settleIn()
        bookTomorrow(s, id, hour: 10)
        XCTAssertNotNil(cloud.values["gigi.tasks"])

        await newDevice()
        let mac = makeStore(); settleIn()
        mac.completeTask(id); mac.flushPendingSave()

        // Both "devices" share this simulator's notifications, so put the phone's one back.
        let c = UNMutableNotificationContent(); c.title = "Session ended"
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "gigi.session.\(id)", content: c,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 9999, repeats: false)))
        use(phone)
        s.syncFromCloud()
        XCTAssertEqual(task(s, id).state, .completed)
        let p = await pending()
        XCTAssertNil(p["gigi.session.\(id)"], "the phone still asks about a task finished on the Mac")
    }

    func testTaskBookedOnAnotherDeviceRemindsHere() async {
        let m = makeStore(), id = add(m, "x")
        settleIn()
        bookTomorrow(m, id, hour: 10)
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests() // a different device
        await newDevice()
        let phone = makeStore()
        phone.syncFromCloud()
        let p = await pending()
        XCTAssertNotNil(p["gigi.session.\(id)"])
    }

    func testTurningOffLapsedAlertsCancelsThem() async {
        let s = makeStore(), id = add(s, "x")
        bookTomorrow(s, id, hour: 10)
        s.lapsedAlert = false; s.save(); s.flushPendingSave()
        var p = await pending()
        XCTAssertNil(p["gigi.session.\(id)"], "the setting is off but the reminder is still queued")
        s.lapsedAlert = true; s.save(); s.flushPendingSave()
        p = await pending()
        XCTAssertNotNil(p["gigi.session.\(id)"])
    }

    func testFreeUsersGetNoProNotifications() async {
        let s = makeStore()
        s.setPro(false)
        add(s, "x"); s.flushPendingSave()
        let p = await pending()
        XCTAssertTrue(p.keys.filter { $0.hasPrefix("gigi.morning") || $0.hasPrefix("gigi.weekly") }.isEmpty, "\(p.keys)")
    }

    func testProUsersGetBoth() async {
        let s = makeStore()
        s.setPro(true)
        add(s, "x"); s.flushPendingSave()
        let p = await pending()
        XCTAssertTrue(p.keys.contains { $0.hasPrefix("gigi.morning") })
        XCTAssertTrue(p.keys.contains { $0.hasPrefix("gigi.weekly") })
    }

    func testMorningSummaryCountsThatMorningsTasks() async {
        let s = makeStore()
        s.setPro(true)
        let id = add(s, "x")
        bookTomorrow(s, id, hour: 10)
        let p = await pending()
        let next = p.filter { $0.key.hasPrefix("gigi.morning") }.values
            .compactMap { r in end(r).map { ($0, r) } }.filter { $0.0 >= tomorrow }.min { $0.0 < $1.0 }
        XCTAssertNotNil(next)
        XCTAssertFalse(next?.1.content.body.contains("All clear") ?? true, "says all clear with a task booked that day")
    }
}
