import XCTest
@testable import GiGi

@MainActor
final class RatingPromptTests: StoreTestCase {

    /// Finishes `perDay` tasks on each day.
    private func finish(_ s: AppStore, _ perDay: Int, on days: [String]) {
        for d in days {
            clock("\(d) 10:00")
            for n in 0..<perDay { s.completeTask(add(s, "\(d) \(n)")) }
        }
    }

    func testNewUsersAreNotAsked() {
        let s = makeStore()
        finish(s, 3, on: ["2026-12-20", "2026-12-21", "2026-12-22"])
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"), "asked after only 9 tasks")
    }

    func testOneBusyDayIsNotEnough() {
        let s = makeStore()
        finish(s, 15, on: ["2026-12-20"])
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"))
        finish(s, 1, on: ["2026-12-21"])
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"))
        finish(s, 1, on: ["2026-12-22"])
        XCTAssertTrue(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"))
    }

    func testDeletedTasksDoNotCount() {
        let s = makeStore()
        finish(s, 4, on: ["2026-12-20", "2026-12-21", "2026-12-22"])
        s.completedTasks.prefix(3).map(\.id).forEach { s.deleteTask($0) }
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"))
    }

    func testAskedRarely() {
        let s = makeStore()
        finish(s, 4, on: ["2026-12-20", "2026-12-21", "2026-12-22"])
        RatingPrompt.markAsked(version: "1.0.3")
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"), "asked twice in a row")
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.4"), "asked again after a quick update")
        clock("2027-04-20 10:00") // 119 days
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.4"))
        clock("2027-04-21 11:00") // 120 days
        XCTAssertFalse(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.3"), "asked twice for the same version")
        XCTAssertTrue(RatingPrompt.isDue(completed: s.completedTasks, version: "1.0.4"))
    }

    func testNotWhileSomethingIsOpen() {
        clock("2026-12-20 10:00")
        let s = makeStore()
        s.showWelcome = false
        XCTAssertFalse(s.isShowingSomething)
        s.showAddTask = true
        XCTAssertTrue(s.isShowingSomething)
    }
}
