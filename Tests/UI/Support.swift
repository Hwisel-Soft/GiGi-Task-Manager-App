import XCTest

/// Launches GiGi with private storage and the given tasks. Real tasks and iCloud are never touched.
class GiGiUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    @discardableResult
    func launch(_ tasks: [[String: Any]] = [], set: [String: String] = [:], welcome: Bool = false, pro: Bool = false, args: [String] = []) -> XCUIApplication {
        app = XCUIApplication()
        var env = ["GIGI_UI_TEST": "1", "GIGI_SET_migratedToAppGroup": "true", "GIGI_SET_calSync": "false"]
        if !welcome || !tasks.isEmpty {
            env["GIGI_TASKS"] = String(data: try! JSONSerialization.data(withJSONObject: tasks), encoding: .utf8)
        }
        set.forEach { env["GIGI_SET_\($0.key)"] = $0.value }
        if pro { env["GIGI_PRO"] = "1" }
        app.launchEnvironment = env
        app.launchArguments = args
        addUIInterruptionMonitor(withDescription: "system prompt") { alert in
            for b in ["Allow", "OK", "Don’t Allow"] where alert.buttons[b].exists { alert.buttons[b].tap(); return true }
            return false
        }
        app.launch()
        return app
    }

    static func day(_ offset: Int) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date())!)
    }

    static func task(_ id: Int, _ title: String, _ state: String = "unscheduled", priority: String = "medium",
                     _ more: [String: Any] = [:]) -> [String: Any] {
        ["id": id, "title": title, "priority": priority, "state": state, "age": 0, "category": "", "notes": "",
         "waitingDays": 0, "createdDate": day(0), "modifiedAt": Date().timeIntervalSince1970]
            .merging(more) { $1 }
    }

    /// Booked `start` minutes from now.
    static func booked(_ id: Int, _ title: String, in start: Int, for mins: Int = 30, _ more: [String: Any] = [:]) -> [String: Any] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mm"
        let p = DateFormatter(); p.locale = f.locale; p.dateFormat = "a"
        let d = DateFormatter(); d.locale = f.locale; d.dateFormat = "yyyy-MM-dd"
        let s = Date().addingTimeInterval(Double(start) * 60), e = s.addingTimeInterval(Double(mins) * 60)
        return task(id, title, "booked", ["bookedDate": d.string(from: s), "startTime": f.string(from: s), "period": p.string(from: s),
                                          "endTime": f.string(from: e), "duration": "\(mins)m"].merging(more) { $1 })
    }

    /// Every kind of task, for looking at screens.
    static var everything: [[String: Any]] {
        [booked(1, "Send the invoice to the client before the end of the week", in: 60, ["category": "Work", "priority": "high"]),
         booked(2, "Team call", in: 26 * 60, ["category": "Meetings"]),
         booked(3, "Carried report", in: 90, ["autoRolled": true, "age": 9, "carriedDays": 2]),
         task(4, "Call the bank", "unscheduled", ["deadline": day(1), "motivation": "Rate expires soon"]),
         task(5, "Overdue form", "unscheduled", ["deadline": day(-3)]),
         task(6, "Contract", "waiting", ["waitingOn": "Sam", "waitingNote": "Signed copy", "followUpDate": day(-1), "waitingSince": day(-4), "waitingDays": 4]),
         task(7, "Quote", "waiting", ["waitingOn": "Alex", "followUpDate": day(4), "waitingSince": day(0)]),
         task(8, "Water the plants", "completed", ["completedDateLabel": day(0), "completedTime": "9:05 AM", "completedAt": Date().timeIntervalSince1970]),
         task(9, "Old idea", "deleted", ["deletedDateLabel": day(-1)])]
    }

    func text(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch }

    func tab(_ name: String) {
        let b = app.tabBars.buttons[name].exists ? app.tabBars.buttons[name] : app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 5), "no \(name) tab"); b.tap()
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
