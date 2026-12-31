import XCTest

/// Opens every screen. Run on several devices and settings, and look at the pictures.
final class ScreenTests: GiGiUITestCase {
    private func tour(_ prefix: String, set: [String: String] = [:], args: [String] = []) {
        continueAfterFailure = true
        launch(Self.everything, set: set, pro: true, args: args)
        for i in 0..<4 { // by position, since the names are translated
            app.tabBars.buttons.element(boundBy: i).tap(); sleep(1); shot("\(prefix)-\(i)-tab")
        }
        app.swipeUp(); sleep(1); shot("\(prefix)-4-settings-bottom")
    }

    func testEnglish() { tour("en") }
    func testDark() { tour("dark", set: ["darkMode": "true"]) }
    func testGreek() { tour("el", args: ["-AppleLanguages", "(el)", "-AppleLocale", "el_GR"]) }
    func testGreekForms() {
        continueAfterFailure = true
        launch(Self.everything, pro: true, args: ["-AppleLanguages", "(el)", "-AppleLocale", "el_GR"])
        text("Contract").tap(); sleep(1); shot("el-detail-waiting")
        app.buttons["Υπενθύμιση"].firstMatch.tap(); sleep(1); shot("el-nudge")
        app.buttons["Ακύρωση"].firstMatch.tap(); app.buttons["Πίσω"].firstMatch.tap()
        text("Send the invoice").tap(); sleep(1); shot("el-detail-booked"); app.swipeUp(); sleep(1); shot("el-detail-bottom")
        app.swipeDown(); app.buttons["Επαναπρογραμματισμός"].firstMatch.tap(); sleep(1); shot("el-book")
        app.buttons["Ακύρωση"].firstMatch.tap(); app.buttons["Πίσω"].firstMatch.tap()
        app.tabBars.buttons.element(boundBy: 2).tap(); sleep(1); shot("el-history")
        app.buttons["Στατιστικά"].firstMatch.tap(); sleep(1); shot("el-insights")
        app.tabBars.buttons.element(boundBy: 3).tap()
        for page in ["Προεπιλογές εργασιών", "Κατηγορίες", "Ειδοποιήσεις", "Siri", "Εμφάνιση"] {
            XCTAssertTrue(text(page).waitForExistence(timeout: 5), page)
            text(page).tap(); sleep(1); shot("el-settings-\(page)"); app.navigationBars.buttons.firstMatch.tap()
        }
    }

    func testGreekForFreeUsers() {
        continueAfterFailure = true
        launch(Self.everything, args: ["-AppleLanguages", "(el)", "-AppleLocale", "el_GR"])
        app.tabBars.buttons.element(boundBy: 2).tap(); sleep(1); shot("el-locked")
        app.buttons["Αναβάθμιση σε Pro"].firstMatch.tap(); sleep(2); shot("el-paywall")
        app.swipeUp(); sleep(1); shot("el-paywall-bottom")
    }

    func testLargeText() { tour("xl", args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]) }

    func testDetailAndSheets() {
        launch(Self.everything)
        text("Contract").tap(); sleep(1); shot("detail-waiting")
        app.buttons["Nudge"].firstMatch.tap(); sleep(1); shot("nudge")
        app.buttons["Cancel"].firstMatch.tap(); app.buttons["Back"].firstMatch.tap()
        text("Send the invoice").tap(); sleep(1); shot("detail-booked")
        app.buttons["Reschedule"].firstMatch.tap(); sleep(1); shot("reschedule")
    }

    func testHistoryForPro() {
        launch(Self.everything, pro: true)
        tab("History")
        XCTAssertTrue(text("Water the plants").waitForExistence(timeout: 5)); shot("history-done")
        app.buttons["Deleted"].firstMatch.tap(); sleep(1)
        XCTAssertTrue(text("Old idea").exists); shot("history-deleted")
        app.buttons["Insights"].firstMatch.tap(); sleep(1); shot("history-insights")
        app.buttons["Deleted"].firstMatch.tap()
        app.buttons["Restore Task"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(text("Old idea").exists)
        tab("Tasks")
        app.swipeUp(); app.swipeUp()
        XCTAssertTrue(text("Old idea").waitForExistence(timeout: 5), "the restored task isn't on the list")
    }

    func testProNotificationSettings() {
        launch(Self.everything, pro: true)
        tab("Settings"); text("Notifications").tap(); sleep(1); shot("pro-notifications")
    }

    func testEverySettingsPage() {
        launch(Self.everything)
        for (i, page) in ["Task Defaults", "Categories", "Calendar Sync", "Notifications", "Siri", "Appearance"].enumerated() {
            tab("Settings")
            let row = text(page); XCTAssertTrue(row.waitForExistence(timeout: 5), page)
            row.tap(); sleep(1); shot("settings-\(i)-\(page)")
            app.navigationBars.buttons.firstMatch.tap()
        }
        text("Upgrade to GiGi Pro").tap(); sleep(2); shot("paywall")
        app.swipeUp(); sleep(1); shot("paywall-bottom")
    }

    func testAccessibility() throws {
        continueAfterFailure = true
        launch(Self.everything)
        for name in ["Tasks", "Calendar", "History", "Settings"] {
            tab(name); sleep(1)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait]) { issue in
                print("A11Y", name, issue.compactDescription, issue.element?.debugDescription.prefix(160) ?? ""); return true
            }
        }
    }
}
