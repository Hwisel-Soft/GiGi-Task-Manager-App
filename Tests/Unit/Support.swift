import XCTest
import UserNotifications
@testable import GiGi

/// Each test gets its own storage and iCloud, and a clock it can set.
@MainActor
class StoreTestCase: XCTestCase {
    var cloud: MemoryCloud!
    private var suites: [String] = []
    private var stores: [AppStore] = []

    override func setUp() async throws {
        cloud = MemoryCloud()
        // Quiet permission, which iOS gives without asking. Without any, iOS drops the requests.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge, .provisional])
        await newDevice()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    override func tearDown() async throws {
        // A save finishes its work 1.5 seconds later. Left alone, that would land in the next test.
        stores.forEach { $0.flushPendingSave() }
        Env.fixedNow = nil
        suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
    }

    /// Switches to a device with empty storage that shares the same iCloud.
    @discardableResult
    func newDevice() async -> UserDefaults {
        let name = "test.\(UUID().uuidString)"
        suites.append(name)
        let d = UserDefaults(suiteName: name)!
        d.set(true, forKey: "gigi.migratedToAppGroup")
        d.set(false, forKey: "gigi.calSync")
        Env.use(defaults: d, cloud: cloud)
        return d
    }

    func use(_ d: UserDefaults) { Env.use(defaults: d, cloud: cloud) }

    /// Local time, e.g. at("2026-12-28 21:30").
    func at(_ s: String) -> Date {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    func clock(_ s: String) { Env.fixedNow = at(s) }

    func makeStore(pro: Bool = true) -> AppStore {
        let s = AppStore()
        s.lapsedAlert = true
        stores.append(s)
        return s
    }

    @discardableResult
    func add(_ store: AppStore, _ title: String, priority: Priority = .medium) -> Int {
        let t = store.quickAdd(title: title)
        store.updatePriority(t.id, priority)
        return t.id
    }

    /// Books through the same form the Book Time sheet uses.
    func book(_ store: AppStore, _ id: Int, _ when: String, _ duration: String = "30m") {
        let d = at(when), cal = Calendar.current
        store.openBookTime(for: id)
        store.bookForm.date = cal.startOfDay(for: d)
        store.bookForm.hour24 = cal.component(.hour, from: d)
        store.bookForm.minute = cal.component(.minute, from: d)
        store.bookForm.duration = duration
        store.bookTask(id)
    }

    /// A new install waits before writing to iCloud. This is a device that has been in use.
    func settleIn() { Env.defaults.set(1.0, forKey: "gigi.installedAt") }

    func task(_ store: AppStore, _ id: Int) -> GTask { store.tasks.first { $0.id == id }! }

    func pending() async -> [String: UNNotificationRequest] {
        // iOS adds them one by one, more slowly on a busy Mac. Wait until the list stops changing.
        var all: [UNNotificationRequest] = [], last = -1
        for _ in 0..<12 where all.count != last {
            last = all.count
            try? await Task.sleep(for: .milliseconds(250))
            all = await UNUserNotificationCenter.current().pendingNotificationRequests()
        }
        return Dictionary(uniqueKeysWithValues: all.map { ($0.identifier, $0) })
    }
}
