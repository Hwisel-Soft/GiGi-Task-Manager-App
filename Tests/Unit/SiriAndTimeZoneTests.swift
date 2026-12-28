import XCTest
import AppIntents
@testable import GiGi

/// Runs each Siri action the way Siri does once it has understood the words.
@MainActor
final class SiriTests: StoreTestCase {
    var store: AppStore!

    override func setUp() async throws {
        try await super.setUp()
        clock("2026-12-28 09:00")
        store = makeStore()
    }

    func testAddTask() async throws {
        let i = AddTaskIntent(); i.taskTitle = "  Call the dentist "
        _ = try await i.perform()
        XCTAssertEqual(store.tasks.map(\.title), ["Call the dentist"])
        XCTAssertEqual(store.tasks.first?.state, .unscheduled)
    }

    func testAddTaskAsksAgainWhenNothingWasSaid() async {
        let i = AddTaskIntent(); i.taskTitle = "   "
        do { _ = try await i.perform(); XCTFail("accepted an empty task") } catch {}
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testScheduleThenComplete() async throws {
        let id = add(store, "Invoice")
        let s = ScheduleTaskIntent(); s.task = TaskEntity(task(store, id)); s.when = at("2026-12-28 13:50")
        _ = try await s.perform()
        XCTAssertEqual(task(store, id).state, .booked)
        XCTAssertEqual(store.startDate(of: task(store, id)), at("2026-12-28 14:00"))
        let c = CompleteTaskIntent(); c.task = TaskEntity(task(store, id))
        _ = try await c.perform()
        XCTAssertEqual(task(store, id).state, .completed)
        XCTAssertEqual(store.completedHistory.map(\.id), [id])
        XCTAssertNil(store.celebration)
    }

    func testScheduleRefusesAPastTime() async {
        let id = add(store, "Invoice")
        let s = ScheduleTaskIntent(); s.task = TaskEntity(task(store, id)); s.when = at("2026-12-28 08:00")
        do { _ = try await s.perform(); XCTFail("booked in the past") } catch {}
        XCTAssertEqual(task(store, id).state, .unscheduled)
    }

    func testQuestionsAnswerWithAndWithoutTasks() async throws {
        func askAll() async throws {
            _ = try await TodayTasksIntent().perform()
            _ = try await NextTaskIntent().perform()
            _ = try await OverdueTasksIntent().perform()
            _ = try await ProgressIntent().perform()
        }
        try await askAll()
        for i in 1...7 { book(store, add(store, "Task \(i)"), "2026-12-28 1\(i):00") }
        try await askAll()
        clock("2026-12-28 12:00")
        try await askAll()
        XCTAssertEqual(store.lapsedTasks.count, 1)
    }

    func testFindsTasksByName() async throws {
        add(store, "Call the dentist"); add(store, "Invoice")
        let found = try await TaskQuery().entities(matching: "DENTIST")
        XCTAssertEqual(found.map(\.title), ["Call the dentist"])
        let all = try await TaskQuery().suggestedEntities()
        XCTAssertEqual(all.count, 2)
    }
}

@MainActor
final class TimeZoneTests: StoreTestCase {
    private let home = NSTimeZone.default

    override func setUp() async throws {
        NSTimeZone.default = TimeZone(identifier: "America/Toronto")!
        try await super.setUp()
    }

    override func tearDown() async throws {
        try await super.tearDown()
        NSTimeZone.default = home
    }

    func testTravelKeepsTheClockTime() async throws {
        clock("2026-12-28 09:00"); settleIn()
        let s = makeStore(), id = add(s, "Meeting")
        book(s, id, "2026-12-29 10:00")
        NSTimeZone.default = TimeZone(identifier: "Europe/Athens")!
        clock("2026-12-28 20:00")
        s.syncFromCloud()
        XCTAssertEqual(s.startDate(of: task(s, id)), at("2026-12-29 10:00"))
        let r = s.reminders.first { $0.id.contains("\(id)") }
        XCTAssertEqual(r?.date, at("2026-12-29 10:30"))
    }

    func testClocksGoForward() async throws {
        clock("2027-03-13 09:00")
        let s = makeStore(), id = add(s, "Carried")
        book(s, id, "2027-03-13 10:00")
        clock("2027-03-14 09:00")
        s.syncFromCloud()
        XCTAssertEqual(task(s, id).bookedDate, "2027-03-14")
        XCTAssertEqual(s.startDate(of: task(s, id)), at("2027-03-14 10:00"))
        // 2:30 AM does not exist that day. It must still get a time, on the same day.
        let night = add(s, "Night")
        clock("2027-03-13 09:00")
        book(s, night, "2027-03-14 01:30", "2h")
        XCTAssertGreaterThan(s.endDate(of: task(s, night))!, s.startDate(of: task(s, night))!)
    }

    func testStreakCrossesBothClockChanges() async throws {
        for (first, last) in [("2027-03-12", 5), ("2026-10-30", 5)] {
            await newDevice()
            clock("\(first) 23:30")
            let s = makeStore()
            for d in 0..<last {
                let day = Calendar.current.date(byAdding: .day, value: d, to: at("\(first) 23:30"))!
                Env.fixedNow = day
                s.completeTask(add(s, "Day \(d)"))
            }
            XCTAssertEqual(s.streakDays, last, first)
        }
    }
}
