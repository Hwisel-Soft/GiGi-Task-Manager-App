import XCTest
@testable import GiGi

@MainActor
final class ProgressTests: StoreTestCase {

    func testStarsDoNotGrowAfterATaskIsDone() {
        clock("2026-12-20 09:00")
        let s = makeStore(), id = add(s, "One star")
        s.completeTask(id)
        XCTAssertEqual(s.totalStars, 1)
        clock("2026-12-28 09:00")
        s.autoUpdateAges()
        XCTAssertEqual(s.totalStars, 1, "a finished task earned another star by getting older")
        XCTAssertEqual(task(s, id).age, 0, "a finished task keeps ageing, which inflates Avg. Days")
    }

    func testStars() {
        clock("2026-12-20 09:00")
        let s = makeStore(), id = add(s, "Hard one", priority: .high)
        clock("2026-12-22 09:00"); s.autoUpdateAges()
        s.completeTask(id)
        XCTAssertEqual(s.totalStars, 3) // done + high priority + carried
    }

    func testStreakAllowsOneRestDayInSeven() {
        let s = makeStore()
        func done(_ day: String) { clock("\(day) 10:00"); s.completeTask(add(s, day)) }
        done("2026-12-22"); done("2026-12-23"); done("2026-12-25")
        clock("2026-12-26 09:00")
        XCTAssertEqual(s.streakDays, 3)
        clock("2026-12-28 09:00")
        XCTAssertEqual(s.streakDays, 0, "two missed days within a week end the streak")
    }

    func testStreakAcrossClockChanges() {
        let s = makeStore()
        for day in ["2026-03-06", "2026-03-07", "2026-03-08", "2026-03-09", "2026-03-10"] {
            clock("\(day) 23:30"); s.completeTask(add(s, day))
        }
        XCTAssertEqual(s.streakDays, 5)
        for day in ["2026-10-30", "2026-10-31", "2026-11-01", "2026-11-02"] {
            clock("\(day) 00:15"); s.completeTask(add(s, day))
        }
        XCTAssertEqual(s.streakDays, 4)
    }

    func testCalendarDaysAcrossClockChanges() {
        for d in ["2026-03-08 00:00", "2026-03-08 23:59", "2026-11-01 00:00", "2026-11-01 23:59", "2027-01-01 12:00"] {
            let day = CalDay.index(of: at(d))
            XCTAssertEqual(CalDay.iso(day), String(d.prefix(10)))
            XCTAssertEqual(CalDay.weekday(day) + 1, Calendar.current.component(.weekday, from: at(d)))
        }
    }

    func testTodaysProgress() {
        clock("2026-12-28 09:00")
        let s = makeStore(), a = add(s, "a"), b = add(s, "b"), later = add(s, "later")
        _ = add(s, "not booked")
        book(s, a, "2026-12-28 10:00"); book(s, b, "2026-12-28 11:00"); book(s, later, "2026-12-29 11:00")
        s.completeTask(a)
        XCTAssertEqual(s.dayProgress.done, 1)
        XCTAssertEqual(s.dayProgress.remaining, 1)
        clock("2026-12-28 13:00") // b has lapsed but still counts
        XCTAssertEqual(s.dayProgress.remaining, 1)
    }

    func testWidgetListsOpenTasksOnly() {
        clock("2026-12-28 09:00")
        let s = makeStore(), a = add(s, "a"), b = add(s, "b"), c = add(s, "c")
        book(s, a, "2026-12-28 10:00"); book(s, b, "2026-12-28 23:30", "1h"); book(s, c, "2026-12-29 08:00")
        let snap = s.widgetSnapshot
        XCTAssertEqual(snap.items(at: at("2026-12-28 09:30")).map(\.session.title), ["a", "b", "c"])
        XCTAssertEqual(snap.items(at: at("2026-12-28 10:30")).map(\.session.title), ["b", "a", "c"])
        let night = snap.items(at: at("2026-12-29 00:10"))
        XCTAssertEqual(night.first?.session.title, "b", "a session running past midnight left the widget")
        XCTAssertEqual(night.first?.session.end, at("2026-12-29 00:30"))
        s.completeTask(a)
        XCTAssertFalse(s.widgetSnapshot.sessions.contains { $0.title == "a" })
    }
}
