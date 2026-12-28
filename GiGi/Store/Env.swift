import Foundation

/// The parts of iCloud's key-value store that GiGi uses, so tests can stand in for another device.
protocol CloudStore: AnyObject {
    func object(forKey key: String) -> Any?
    func data(forKey key: String) -> Data?
    func string(forKey key: String) -> String?
    func bool(forKey key: String) -> Bool
    func longLong(forKey key: String) -> Int64
    func set(_ value: Any?, forKey key: String)
    @discardableResult func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: CloudStore {}

/// Where GiGi keeps its data, and what time it is. Tests replace these; a release build can't.
enum Env {
    private(set) static var defaults: UserDefaults = UserDefaults(suiteName: "group.com.johnnassar.GiGi") ?? .standard
    private(set) static var cloud: CloudStore = NSUbiquitousKeyValueStore.default

    #if DEBUG
    static var fixedNow: Date?
    static var now: Date { fixedNow ?? Date() }

    /// Set while the unit tests are using the app as their host.
    static let isUnitTestHost = ProcessInfo.processInfo.environment["GIGI_UNIT_TESTS"] != nil

    static func use(defaults: UserDefaults, cloud: CloudStore) {
        self.defaults = defaults
        self.cloud = cloud
    }

    /// UI tests launch the app with GIGI_UI_TEST set: private, empty storage, and tasks from GIGI_TASKS.
    static func prepareForUITests() {
        let env = ProcessInfo.processInfo.environment
        guard env["GIGI_UI_TEST"] != nil || isUnitTestHost else { return }
        let name = "gigi.uitest"
        let suite = UserDefaults(suiteName: name)!
        if env["GIGI_KEEP_DATA"] == nil { suite.removePersistentDomain(forName: name) }
        use(defaults: suite, cloud: MemoryCloud())
        if let json = env["GIGI_TASKS"] {
            suite.set(Data(json.utf8), forKey: "gigi.tasks")
            suite.set(100, forKey: "gigi.nextId")
        }
        for (key, value) in env where key.hasPrefix("GIGI_SET_") {
            let name = "gigi." + key.dropFirst("GIGI_SET_".count)
            if value == "true" || value == "false" { suite.set(value == "true", forKey: name) }
            else if let n = Int(value) { suite.set(n, forKey: name) }
            else { suite.set(value, forKey: name) }
        }
    }
    #else
    static var now: Date { Date() }
    #endif
}

#if DEBUG
/// iCloud in memory. Two stores sharing one behave like two devices.
final class MemoryCloud: CloudStore {
    var values: [String: Any] = [:]
    func object(forKey key: String) -> Any? { values[key] }
    func data(forKey key: String) -> Data? { values[key] as? Data }
    func string(forKey key: String) -> String? { values[key] as? String }
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func longLong(forKey key: String) -> Int64 { (values[key] as? NSNumber)?.int64Value ?? 0 }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func synchronize() -> Bool { true }
}
#endif
