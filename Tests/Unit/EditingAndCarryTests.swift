import XCTest
@testable import GiGi

/// Changing a task after it's added, days carried, starter categories and the yearly saving.
@MainActor
final class EditingAndCarryTests: StoreTestCase {

    // MARK: Editing

    func testLengtheningABookedTaskMovesItsEndAndReminder() async {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Report")
        book(s, id, "2026-12-28 11:30", "30m")
        s.updateDuration(id, "1h") // crosses noon
        XCTAssertEqual(s.timeRangeLabel(task(s, id)), "11:30 AM – 12:30 PM")
        XCTAssertEqual(s.endDate(of: task(s, id)), at("2026-12-28 12:30"))
        XCTAssertEqual(task(s, id).duration, "1h")
        clock("2026-12-28 12:15"); XCTAssertNil(s.lapsedTask, "asked at the old end")
        clock("2026-12-28 12:30"); XCTAssertEqual(s.lapsedTask?.id, id)
    }

    func testLengtheningPastMidnight() {
        clock("2026-12-28 21:00")
        let s = makeStore(), id = add(s, "Late")
        book(s, id, "2026-12-28 23:30", "15m")
        s.updateDuration(id, "2h")
        XCTAssertEqual(s.endDate(of: task(s, id)), at("2026-12-29 01:30"))
    }

    func testMoreTimeOnAnEndedSessionAsksAgainAtTheNewEnd() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Overrun")
        book(s, id, "2026-12-28 10:00", "15m")
        clock("2026-12-28 10:20"); XCTAssertEqual(s.lapsedTask?.id, id)
        s.dismissLapse(id); XCTAssertNil(s.lapsedTask)
        s.updateDuration(id, "30m")
        XCTAssertFalse(s.isLapsed(task(s, id)))
        clock("2026-12-28 10:30"); XCTAssertEqual(s.lapsedTask?.id, id)
    }

    func testDurationOfAnUnscheduledTaskIsUsedWhenBooking() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Later")
        s.updateDuration(id, "2h")
        XCTAssertNil(task(s, id).endTime)
        s.openBookTime(for: id)
        XCTAssertEqual(s.bookForm.duration, "2h")
    }

    func testOverlapAfterLengthening() {
        clock("2026-12-28 09:00")
        let s = makeStore(), a = add(s, "a"), b = add(s, "b")
        book(s, a, "2026-12-28 10:00", "30m"); book(s, b, "2026-12-28 10:30", "30m")
        XCTAssertNil(s.overlap(with: task(s, a)), "back to back isn't an overlap")
        s.updateDuration(a, "45m")
        XCTAssertEqual(s.overlap(with: task(s, a))?.id, b)
        s.completeTask(b)
        XCTAssertNil(s.overlap(with: task(s, a)))
    }

    func testCategoryAndDeadlineReachTheOtherDevice() async {
        clock("2026-12-28 09:00")
        let phone = Env.defaults
        let s = makeStore(), id = add(s, "Shared"); settleIn()
        s.flushPendingSave()
        clock("2026-12-28 09:05")
        s.updateCategory(id, "Client"); s.updateDeadline(id, "2026-12-31"); s.updateDuration(id, "45m")
        s.flushPendingSave()
        await newDevice()
        let mac = makeStore()
        XCTAssertEqual(task(mac, id).category, "Client")
        XCTAssertEqual(task(mac, id).deadline, "2026-12-31")
        XCTAssertEqual(task(mac, id).duration, "45m")
        use(phone)
        clock("2026-12-28 09:10"); s.updateDeadline(id, "")
        XCTAssertNil(task(s, id).deadline)
    }

    // MARK: Days carried

    func testWaitingAroundIsNotBeingCarried() {
        clock("2026-12-20 09:00")
        let s = makeStore(), id = add(s, "Someday")
        clock("2026-12-28 09:00"); s.autoUpdateAges()
        XCTAssertNil(task(s, id).carriedDays, "a task that was never booked says it was carried")
        XCTAssertEqual(task(s, id).age, 8) // still used for Avg. Days
    }

    func testDaysCarriedAddUp() {
        clock("2026-12-20 09:00")
        let s = makeStore(), id = add(s, "Slips")
        clock("2026-12-25 09:00")
        book(s, id, "2026-12-25 10:00")
        XCTAssertNil(task(s, id).carriedDays)
        clock("2026-12-27 08:00"); s.autoUpdateAges(); s.autoUpdateAges()
        XCTAssertEqual(task(s, id).carriedDays, 2)
        clock("2026-12-27 10:30"); s.carryForward(id)
        XCTAssertEqual(task(s, id).bookedDate, "2026-12-28")
        XCTAssertEqual(task(s, id).carriedDays, 3)
        s.completeTask(id); s.restoreTask(id)
        XCTAssertNil(task(s, id).carriedDays)
    }

    // MARK: Starter categories

    func testNewUsersStartWithinTheFreeLimit() {
        XCTAssertEqual(makeStore().categories.map(\.name), ["Work", "Meetings", "Client"])
    }

    func testPeopleWhoHaveFiveCategoriesKeepThem() async {
        settleIn()
        let five = ["Work", "Design", "Dev", "Meetings", "Client"].enumerated().map { GCategory(id: $0.offset + 1, name: $0.element, color: "#3D5AFE") }
        Env.defaults.set(try! JSONEncoder().encode(five), forKey: "gigi.categories")
        Env.defaults.set(try! JSONEncoder().encode([GTask]()), forKey: "gigi.tasks")
        let s = makeStore(); add(s, "x"); s.flushPendingSave()
        XCTAssertEqual(s.categories, five)
        await newDevice() // A new device must take these, not replace them with the three.
        let other = makeStore(); add(other, "y"); settleIn(); other.flushPendingSave()
        XCTAssertEqual(other.categories, five)
        XCTAssertEqual(cloud.data(forKey: "gigi.categories").flatMap { try? JSONDecoder().decode([GCategory].self, from: $0) }, five)
    }

    // MARK: Yearly saving

    func testYearlySaving() {
        let f = SubscriptionStore.saving
        XCTAssertEqual(f(Decimal(string: "1.99")!, Decimal(string: "14.99")!), 37)
        XCTAssertEqual(f(300, 2500), 30) // e.g. yen
        XCTAssertNil(f(1, 12)); XCTAssertNil(f(1, 15)); XCTAssertNil(f(0, 10))
    }
}
