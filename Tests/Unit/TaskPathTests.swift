import XCTest
import UserNotifications
@testable import GiGi

/// What a person does with a task, from adding it to finding it in History.
@MainActor
final class TaskPathTests: StoreTestCase {

    func testAddBookCompleteReachesHistory() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Call the bank")
        XCTAssertEqual(s.unscheduledTasks.map(\.id), [id])
        book(s, id, "2026-12-28 10:00", "1h")
        XCTAssertEqual(s.scheduledTasks.map(\.id), [id])
        XCTAssertEqual(s.timeRangeLabel(task(s, id)), "10:00 – 11:00 AM")
        s.completeTask(id)
        XCTAssertEqual(s.completedHistory.map(\.id), [id])
        XCTAssertEqual(s.dayProgress.done, 1)
        XCTAssertTrue(s.scheduledTasks.isEmpty)
    }

    func testTimesAcrossNoonAndMidnight() {
        clock("2026-12-28 08:00")
        let s = makeStore(), id = add(s, "Long one")
        for (start, length, label) in [("11:30", "1h", "11:30 AM – 12:30 PM"), ("11:00", "2h", "11:00 AM – 1:00 PM"),
                                       ("12:00", "1h", "12:00 – 1:00 PM"), ("22:30", "2h", "10:30 PM – 12:30 AM"),
                                       ("23:00", "1h", "11:00 PM – 12:00 AM"), ("23:45", "15m", "11:45 PM – 12:00 AM")] {
            book(s, id, "2026-12-28 \(start)", length)
            XCTAssertEqual(s.timeRangeLabel(task(s, id)), label)
        }
        book(s, id, "2026-12-29 00:00", "30m")
        XCTAssertEqual(s.timeRangeLabel(task(s, id)), "12:00 – 12:30 AM")
    }

    func testBookingAPastTimeChangesNothing() {
        clock("2026-12-28 15:00")
        let s = makeStore(), id = add(s, "Too late")
        book(s, id, "2026-12-28 16:00")
        let before = task(s, id)
        book(s, id, "2026-12-28 14:00")
        XCTAssertEqual(task(s, id).startTime, before.startTime)
        XCTAssertEqual(task(s, id).period, before.period)
    }

    func testCarryForwardKeepsTheTime() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Report")
        book(s, id, "2026-12-28 10:00")
        clock("2026-12-28 10:45")
        XCTAssertEqual(s.lapsedTask?.id, id)
        s.carryForward(id)
        XCTAssertNil(s.lapsedTask)
        XCTAssertEqual(task(s, id).bookedDate, "2026-12-29")
        XCTAssertEqual(s.lapsedTasks.map(\.id), [id])
        XCTAssertEqual(s.timeRangeLabel(task(s, id)), "10:00 – 10:30 AM")
        XCTAssertEqual(s.dayProgress.remaining, 0)
    }

    func testOverdueTaskRollsToToday() {
        clock("2026-12-25 09:00")
        let s = makeStore(), id = add(s, "Left over")
        book(s, id, "2026-12-25 10:00")
        clock("2026-12-28 08:00")
        s.autoUpdateAges()
        XCTAssertEqual(task(s, id).bookedDate, "2026-12-28")
        XCTAssertEqual(task(s, id).autoRolled, true)
        XCTAssertEqual(task(s, id).age, 3)
    }

    func testSessionEndsExactlyOnTheMinute() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Quick one")
        book(s, id, "2026-12-28 10:00", "15m")
        clock("2026-12-28 10:14")
        XCTAssertNil(s.lapsedTask)
        clock("2026-12-28 10:15") // The notification arrives now, so the popup has to be there too.
        XCTAssertEqual(s.lapsedTask?.id, id)
    }

    func testSessionEndingAtOrAfterMidnightLapses() {
        clock("2026-12-28 21:00")
        let s = makeStore(), id = add(s, "Night shift")
        book(s, id, "2026-12-28 23:30", "1h")
        clock("2026-12-29 00:10") // still under way
        s.autoUpdateAges()
        XCTAssertEqual(task(s, id).bookedDate, "2026-12-28", "moved to a new day while it was still running")
        XCTAssertNil(s.lapsedTask)
        clock("2026-12-29 00:30")
        XCTAssertEqual(s.lapsedTask?.id, id)
    }

    func testRestoredTaskStartsClean() {
        clock("2026-12-27 09:00")
        let s = makeStore(), id = add(s, "Again")
        book(s, id, "2026-12-27 10:00")
        clock("2026-12-28 09:00"); s.autoUpdateAges()
        s.completeTask(id)
        s.restoreTask(id)
        let t = task(s, id)
        XCTAssertEqual(t.state, .unscheduled)
        XCTAssertNil(s.timeRangeLabel(t), "an unscheduled task still shows its old time")
        XCTAssertNotEqual(t.autoRolled, true, "an unscheduled task still says Carried over")
    }

    func testAddingFromTheCalendarBooksThatDay() {
        clock("2026-12-28 09:00")
        let s = makeStore()
        s.openAddTask(on: Calendar.current.startOfDay(for: at("2027-01-01 00:00")))
        s.addForm.title = "New Year"
        s.addTask()
        XCTAssertTrue(s.showBookTime)
        XCTAssertEqual(Calendar.current.component(.day, from: s.bookForm.date), 1)
        // From a day that has passed, it falls back to today.
        s.openAddTask(on: Calendar.current.startOfDay(for: at("2026-12-20 00:00")))
        s.addForm.title = "Past"
        s.addTask()
        XCTAssertEqual(Calendar.current.component(.day, from: s.bookForm.date), 28)
    }

    func testOpeningANewDayMovesTheCalendarToToday() {
        clock("2026-12-28 22:00")
        let s = makeStore(), id = add(s, "Unfinished")
        book(s, id, "2026-12-28 22:15", "15m")
        XCTAssertEqual(s.calDay, CalDay.today)
        clock("2026-12-29 08:00"); s.syncFromCloud()
        XCTAssertEqual(s.calDay, CalDay.today)
        XCTAssertEqual(task(s, id).bookedDate, "2026-12-29", "not carried over while the app stayed open")
    }

    func testAnEditThatChangesNothingIsNotStamped() {
        let s = makeStore()
        clock("2026-12-28 09:00")
        let id = add(s, "x"), stamp = task(s, id).modifiedAt
        clock("2026-12-28 10:00")
        s.updateNotes(id, ""); s.updateTitle(id, "x ")
        XCTAssertEqual(task(s, id).modifiedAt, stamp)
    }

    func testCancelledCalendarAddDoesNotAffectTheNextBooking() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Other task")
        // Calendar on Friday: tap +, then Cancel.
        s.openAddTask(on: Calendar.current.startOfDay(for: at("2027-01-01 00:00")))
        s.showAddTask = false
        // Later, schedule another task from the Tasks tab.
        s.openBookTime(for: id)
        XCTAssertEqual(Calendar.current.component(.day, from: s.bookForm.date), 28, "opened on the cancelled day")
    }

    func testScheduledListIsInDateOrder() {
        clock("2026-12-28 09:00")
        let s = makeStore()
        let late = add(s, "Today 3 PM"), early = add(s, "Tomorrow 9 AM")
        book(s, late, "2026-12-28 15:00"); book(s, early, "2026-12-29 09:00")
        XCTAssertEqual(s.scheduledTasks.map(\.id), [late, early])
    }

    func testWaitingAndGotIt() {
        clock("2026-12-28 09:00")
        let s = makeStore(), id = add(s, "Contract")
        book(s, id, "2026-12-30 10:00")
        s.waitForm.name = "Sam"; s.waitForm.followUpDate = "2026-12-29"
        s.moveToWaiting(id)
        XCTAssertEqual(s.waitingTasks.map(\.id), [id])
        XCTAssertFalse(s.isFollowUpDue(task(s, id)))
        clock("2026-12-29 09:00")
        XCTAssertTrue(s.isFollowUpDue(task(s, id)))
        s.unblockTask(id)
        XCTAssertEqual(task(s, id).state, .booked)
    }

    func testOverlapWarning() {
        clock("2026-12-28 09:00")
        let s = makeStore(), a = add(s, "A"), b = add(s, "B")
        book(s, a, "2026-12-28 10:00", "1h")
        s.openBookTime(for: b)
        s.bookForm.date = Calendar.current.startOfDay(for: Env.now)
        XCTAssertEqual(s.conflictingTask(hour: 10, minute: 30, period: "AM", duration: "15m", excludeId: b)?.id, a)
        XCTAssertNil(s.conflictingTask(hour: 11, minute: 0, period: "AM", duration: "15m", excludeId: b))
        XCTAssertNil(s.conflictingTask(hour: 9, minute: 30, period: "AM", duration: "30m", excludeId: b))
    }

    func testHistoryIsLatestFirstAndUsesTwelveHourTimes() {
        let s = makeStore()
        clock("2026-12-28 08:00")
        let a = add(s, "a"), b = add(s, "b"), c = add(s, "c")
        clock("2026-12-28 11:00"); s.completeTask(a)
        clock("2026-12-28 14:05"); s.completeTask(b)
        clock("2026-12-28 23:10"); s.completeTask(c)
        s.updateNotes(a, "edited later")
        XCTAssertEqual(s.completedHistory.map(\.id), [c, b, a])
        XCTAssertEqual(s.completedHistory[1].completedTime, "2:05 PM")
    }

    func testNudgeMessageKeepsEveryCharacter() {
        let url = URL(string: "sms:?body=" + NudgeSheet.encode("Q&A #2 = 100% + tax?"))
        XCTAssertEqual(url?.absoluteString, "sms:?body=Q%26A%20%232%20%3D%20100%25%20%2B%20tax%3F")
    }

    func testRenamingAndDeletingACategoryUpdatesTasks() {
        let s = makeStore(), id = add(s, "Tagged")
        s.tasks[0].category = "Work"
        s.editingCategoryId = 1; s.catForm = CatForm(name: "Office", color: "#000000"); s.saveCategory()
        XCTAssertEqual(task(s, id).category, "Office")
        s.deleteCategory(1)
        XCTAssertEqual(task(s, id).category, "")
    }
}
