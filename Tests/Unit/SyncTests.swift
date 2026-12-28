import XCTest
@testable import GiGi

/// Two devices sharing one iCloud.
@MainActor
final class SyncTests: StoreTestCase {
    private var phone: UserDefaults!, mac: UserDefaults!

    override func setUp() async throws {
        try await super.setUp()
        phone = Env.defaults
    }

    /// Runs `body` as one of the devices, then sends its changes.
    private func on(_ d: UserDefaults, _ s: AppStore, _ body: () -> Void) { use(d); s.syncFromCloud(); body(); s.flushPendingSave() }

    private func pair() async -> (AppStore, AppStore, Int) {
        let p = makeStore(); settleIn()
        let id = add(p, "Shared")
        p.flushPendingSave()
        mac = await newDevice()
        let m = makeStore(); settleIn()
        XCTAssertEqual(m.tasks.map(\.id), [id])
        return (p, m, id)
    }

    func testFinishedTaskIsNotReopened() async {
        let (p, m, id) = await pair()
        use(phone); p.completeTask(id); p.flushPendingSave()
        // The Mac hasn't heard yet and saves its older list.
        use(mac); m.save(); m.flushPendingSave()
        XCTAssertEqual(task(m, id).state, .completed)
        on(phone, p) {}
        XCTAssertEqual(task(p, id).state, .completed)
    }

    func testTasksAddedOnBothAreKept() async {
        let (p, m, _) = await pair()
        use(phone); let a = add(p, "From phone")
        use(mac); let b = add(m, "From Mac")
        if a == b { XCTFail("same number given on both devices") }
        use(phone); p.flushPendingSave()
        use(mac); m.flushPendingSave()
        on(phone, p) {}
        XCTAssertEqual(Set(p.tasks.map(\.title)), ["Shared", "From phone", "From Mac"])
    }

    func testSettingChangedElsewhereSticks() async {
        let (p, m, _) = await pair()
        use(mac); m.darkMode = true; m.save(); m.flushPendingSave()
        // The phone comes back to the front, which is when GiGiApp syncs and saves.
        use(phone); p.syncFromCloud(); p.save(); p.flushPendingSave()
        XCTAssertTrue(p.darkMode, "the phone didn't pick up the change")
        XCTAssertTrue(cloud.bool(forKey: "gigi.darkMode"), "the phone put the old setting back")
    }

    func testSettingJustChangedIsNotReverted() async {
        let (p, _, _) = await pair()
        use(phone)
        p.darkMode = true; p.save()
        p.syncFromCloud() // The app checks iCloud every minute, and can do it before the change is sent.
        p.flushPendingSave()
        XCTAssertTrue(p.darkMode)
        XCTAssertTrue(cloud.bool(forKey: "gigi.darkMode"), "the old setting was sent in place of the new one")
    }

    func testCategoryAddedElsewhereSticks() async {
        let (p, m, _) = await pair()
        use(mac); m.catForm = CatForm(name: "Garden", color: "#00FF00"); m.saveCategory(); m.flushPendingSave()
        use(phone); p.syncFromCloud(); p.save(); p.flushPendingSave()
        XCTAssertTrue(p.categories.contains { $0.name == "Garden" })
        use(mac); m.syncFromCloud()
        XCTAssertTrue(m.categories.contains { $0.name == "Garden" }, "the phone removed the Mac's new category")
    }

    func testCalendarChoiceStaysOnEachDevice() async {
        let (p, m, _) = await pair()
        use(phone); p.calSync = true; p.save(); p.flushPendingSave()
        use(mac); m.calSync = false; m.save(); m.flushPendingSave() // e.g. calendar access refused on the Mac
        use(phone); p.syncFromCloud()
        XCTAssertTrue(p.calSync, "refusing calendar access on one device turned it off on the other")
    }

    func testNewInstallDoesNotReplaceICloud() async {
        let (_, m, id) = await pair()
        _ = m
        await newDevice()
        let full = cloud.values; cloud.values = [:] // iCloud hasn't arrived yet
        let fresh = makeStore(); add(fresh, "First task"); fresh.flushPendingSave()
        XCTAssertNil(cloud.values["gigi.tasks"])
        cloud.values = full
        fresh.syncFromCloud(); fresh.save(); fresh.flushPendingSave()
        XCTAssertEqual(Set(fresh.tasks.map(\.title)), ["Shared", "First task"])
        XCTAssertNotNil(fresh.tasks.first { $0.id == id })
    }

    func testDataFromTheAppStoreVersionStillLoads() throws {
        // 1.0.1 (build 42) saved neither modifiedAt nor completedAt.
        let old = """
        [{"id":12,"title":"Old","priority":"high","state":"booked","age":2,"category":"Work","notes":"","waitingDays":0,
          "startTime":"9:00","endTime":"10:00","period":"AM","bookedDate":"2026-12-28","duration":"1h","createdDate":"2026-12-26"},
         {"id":13,"title":"Done","priority":"low","state":"completed","age":0,"category":"","notes":"","waitingDays":0,
          "completedTime":"3:05 PM","completedDateLabel":"2026-12-27"}]
        """
        clock("2026-12-28 08:00")
        Env.defaults.set(Data(old.utf8), forKey: "gigi.tasks")
        let s = makeStore(); s.autoUpdateAges()
        XCTAssertEqual(s.scheduledTasks.map(\.title), ["Old"])
        XCTAssertEqual(s.completedHistory.map(\.title), ["Done"])
        XCTAssertFalse(s.showWelcome)
    }

    /// iCloud's key-value store holds 1 MB. This records how many tasks fit.
    func testHowManyTasksFitInICloud() throws {
        clock("2026-12-28 09:00")
        let s = makeStore()
        for i in 0..<200 {
            s.tasks.append(GTask(id: 1_800_000_000 + i, title: "A fairly typical task title \(i)", priority: .medium,
                state: .completed, age: 1, category: "Work", notes: i % 4 == 0 ? String(repeating: "note ", count: 20) : "",
                startTime: "10:00", endTime: "10:30", period: "AM", waitingDays: 0, completedTime: "10:20 AM",
                completedDateLabel: "2026-12-20", duration: "30m", bookedDate: "2026-12-20", createdDate: "2026-12-19",
                modifiedAt: 1_800_000_000.5))
        }
        let each = try JSONEncoder().encode(s.tasks).count / 200
        print("TASKS_THAT_FIT", 1_000_000 / each, "bytes each", each)
        XCTAssertGreaterThan(1_000_000 / each, 1500)
    }
}
