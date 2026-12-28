import XCTest

/// The things people do most, done by tapping and typing.
final class MainPathTests: GiGiUITestCase {

    func testGettingStarted() {
        launch(welcome: true)
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 5) || app.buttons["Continue"].exists, app.debugDescription)
        shot("welcome-1")
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.exists); skip.tap()
        XCTAssertTrue(text("Tasks").waitForExistence(timeout: 5))
        shot("after-skip")
    }

    func testAddEditCompleteAndFindInHistory() {
        launch(set: ["isPro": "true"])
        app.buttons["+"].firstMatch.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Buy milk")
        shot("add-task")
        app.buttons["Add Task"].firstMatch.tap()
        XCTAssertTrue(text("Buy milk").waitForExistence(timeout: 5))
        text("Buy milk").tap()
        let field = app.textViews["Buy milk"].exists ? app.textViews["Buy milk"] : app.textFields["Buy milk"]
        let edit = field.waitForExistence(timeout: 3) ? field : app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Buy milk'")).firstMatch
        XCTAssertTrue(edit.exists)
        edit.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        edit.typeText(" and warm bread")
        shot("detail-edited")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(text("Buy milk and warm bread").waitForExistence(timeout: 5), "typed words were changed")
        text("Buy milk and warm bread").tap()
        app.swipeUp()
        app.buttons["Mark Complete"].firstMatch.tap()
        XCTAssertTrue(text("Tasks").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Buy milk'")).firstMatch.waitForExistence(timeout: 2))
    }

    func testBookFromTaskAndSeeItOnTheCalendar() {
        launch([Self.task(1, "Plan trip")])
        text("Plan trip").tap()
        app.buttons["Schedule"].firstMatch.tap()
        sleep(1); shot("book-time")
        let book = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Book' OR label CONTAINS 'Schedule'")).allElementsBoundByIndex.last { $0.isHittable }
        XCTAssertNotNil(book); book?.tap()
        sleep(1); shot("after-booking")
        XCTAssertTrue(text("Booked").waitForExistence(timeout: 5))
        XCTAssertFalse(text("Synced").exists, "says Synced with calendar sync off")
    }

    func testCalendarAddThenCancelDoesNotAffectTheNextTask() {
        launch([Self.task(1, "Existing")])
        tab("Calendar")
        let plus = app.buttons.matching(NSPredicate(format: "label IN {'+', 'Add', 'Add task', 'Add Task', 'plus'}")).firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5), app.debugDescription); plus.tap()
        app.buttons["Cancel"].firstMatch.tap()
        tab("Tasks")
        app.buttons["+"].firstMatch.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Plain task")
        app.buttons["Add Task"].firstMatch.tap()
        XCTAssertTrue(text("Plain task").waitForExistence(timeout: 5))
        shot("no-booking-sheet")
        XCTAssertTrue(app.buttons["+"].firstMatch.isHittable, "a booking sheet opened by itself")
    }

    func testSessionEndedPopup() {
        launch([Self.booked(1, "First task", in: -20, for: 15), Self.booked(2, "Second task", in: -18, for: 15)])
        XCTAssertTrue(text("SESSION ENDED").waitForExistence(timeout: 8))
        shot("session-ended")
        app.buttons["Later — carry forward"].tap()
        let why = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Adding a reason'")).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 3)); why.tap(); why.typeText("Reason one")
        shot("session-ended-reason")
        XCTAssertTrue(app.buttons["Save & Carry Forward"].isHittable, "the keyboard covers the button")
        app.buttons["Save & Carry Forward"].tap()
        XCTAssertTrue(text("Second task").waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Reason one'")).firstMatch.exists, "the first task's reason is filled in for the second")
        app.buttons["Mark Complete"].firstMatch.tap()
        sleep(1); shot("after-popup")
        XCTAssertFalse(text("SESSION ENDED").exists)
    }

    func testCalendarDaysAndSwiping() {
        launch([Self.booked(1, "Today's task", in: 1), Self.booked(2, "Next week's task", in: 7 * 24 * 60)])
        tab("Calendar")
        let day = { (n: Int) in Calendar.current.date(byAdding: .day, value: n, to: Date())!.formatted(date: .complete, time: .omitted) }
        XCTAssertTrue(app.buttons[day(0)].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[day(0)].isSelected)
        app.buttons["Next week"].tap(); sleep(1)
        XCTAssertTrue(text("Next week's task").isHittable)
        app.buttons["Today"].tap(); sleep(1)
        XCTAssertTrue(app.buttons[day(0)].isSelected)
        app.swipeLeft(); sleep(1)
        XCTAssertTrue(app.buttons[day(1)].isSelected, "swiping didn't move one day")
        app.swipeRight(); sleep(1)
        XCTAssertTrue(app.buttons[day(0)].isSelected)
    }

    func testDataSurvivesClosingTheApp() {
        launch(set: ["isPro": "true"])
        app.buttons["+"].firstMatch.tap()
        let title = app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Keep me")
        app.buttons["Add Task"].firstMatch.tap()
        XCTAssertTrue(text("Keep me").waitForExistence(timeout: 5))
        app.terminate()
        app.launchEnvironment["GIGI_KEEP_DATA"] = "1"; app.launchEnvironment["GIGI_TASKS"] = nil
        app.launch()
        XCTAssertTrue(text("Keep me").waitForExistence(timeout: 8), "a task was lost by closing the app right away")
    }

    func testWaitingFormStartsEmptyForEachTask() {
        launch([Self.task(1, "One"), Self.task(2, "Two")], pro: true)
        text("One").tap(); app.swipeUp()
        app.buttons["Mark as Waiting"].firstMatch.tap()
        let name = app.textFields["Person's name…"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Sam")
        app.buttons["Cancel"].firstMatch.tap()
        app.swipeDown(); app.buttons["Back"].firstMatch.tap()
        text("Two").tap(); app.swipeUp()
        app.buttons["Mark as Waiting"].firstMatch.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertNotEqual(name.value as? String, "Sam")
        shot("waiting-sheet")
    }

    func testWaitingFromTheTaskPageIsPro() {
        launch([Self.task(1, "One")])
        text("One").tap(); app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark as Waiting'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Not Now"].waitForExistence(timeout: 5), "the upgrade screen didn't open")
        XCTAssertFalse(app.textFields["Person's name…"].exists)
        shot("waiting-locked")
    }

    func testAnyoneCanRestoreADeletedTask() {
        launch([Self.task(1, "Oops")])
        text("Oops").tap(); app.swipeUp(); app.swipeUp()
        app.buttons["Delete Task"].firstMatch.tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        tab("History"); sleep(1); shot("history-free")
        XCTAssertTrue(app.buttons["Upgrade to Pro"].exists, "finished tasks aren't locked")
        app.buttons["Insights"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Upgrade to Pro"].waitForExistence(timeout: 3), "insights aren't locked")
        app.buttons["Deleted"].firstMatch.tap()
        XCTAssertTrue(text("Oops").waitForExistence(timeout: 5)); shot("history-free-deleted")
        text("Oops").tap() // its page opens too
        XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 5)); app.buttons["Back"].firstMatch.tap()
        app.buttons["Restore Task"].firstMatch.tap()
        tab("Tasks")
        XCTAssertTrue(text("Oops").waitForExistence(timeout: 5))
    }

    func testChangeDurationCategoryAndDeadline() {
        launch([Self.booked(1, "Report", in: 60, for: 30), Self.booked(2, "Call", in: 95, for: 30)])
        text("Report").tap(); sleep(1); shot("edit-before")
        XCTAssertFalse(text("Overlaps with").exists)
        app.buttons["1h"].tap()
        XCTAssertTrue(text("Overlaps with Call").waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["1h"].isSelected)
        app.buttons["Client"].tap(); XCTAssertTrue(app.buttons["Client"].isSelected)
        if !app.buttons["Add deadline"].isHittable { app.swipeUp() }
        app.buttons["Add deadline"].tap()
        XCTAssertTrue(app.buttons["Remove deadline"].waitForExistence(timeout: 3)); shot("edit-after")
        app.buttons["Back"].firstMatch.tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Report'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5)); XCTAssertTrue(card.label.contains("Client")); shot("edit-list")
    }

    func testFiltersListEachTaskOnce() {
        launch(Self.everything)
        for (filter, title) in [("Lapsed", "Carried report"), ("Waiting", "Contract")] {
            app.buttons[filter].firstMatch.tap(); sleep(1); shot("filter-\(filter)")
            XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).count, 1, "\(title) under \(filter)")
        }
    }

    func testSortStaysAfterOpeningATask() {
        launch(Self.everything)
        app.buttons["Priority"].firstMatch.tap(); sleep(1); shot("sort-sheet")
        let pick = app.buttons["Date Added"].exists ? app.buttons["Date Added"] : app.buttons["Date added"]
        XCTAssertTrue(pick.waitForExistence(timeout: 3) && pick.isHittable, "the last sort choice is cut off"); pick.tap()
        text("Call the bank").tap(); app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label ==[c] 'Date added'")).firstMatch.waitForExistence(timeout: 3), "the sort went back to the default")
    }
}
