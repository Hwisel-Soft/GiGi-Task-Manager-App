import Foundation
import Observation
import SwiftUI
import EventKit

var sharedDefaults: UserDefaults { Env.defaults }

// MARK: - Supporting Types

enum AppTab: String, Hashable, CaseIterable {
    case tasks, calendar, history, settings

    var title: LocalizedStringKey {
        switch self {
        case .tasks:    "Tasks"
        case .calendar: "Calendar"
        case .history:  "History"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .tasks:    "checklist"
        case .calendar: "calendar"
        case .history:  "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

enum HistorySubTab: String, CaseIterable {
    case completed = "Completed"
    case deleted = "Deleted"
    case insights = "Insights"

    var label: LocalizedStringKey {
        switch self { case .completed: "Completed"; case .deleted: "Deleted"; case .insights: "Insights" }
    }
}

enum InsightsPeriod: String, CaseIterable {
    case thisWeek = "This Week"
    case thisMonth = "This Month"
    case lastMonth = "Last Month"
    case allTime = "All Time"

    var label: LocalizedStringKey {
        switch self {
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        case .lastMonth: "Last Month"
        case .allTime: "All Time"
        }
    }
}

struct AddForm {
    var title: String = ""
    var priority: Priority = .medium
    var duration: String = "30m"
    var notes: String = ""
    var motivation: String = ""
    var deadline: String = ""
    var category: String = ""
}

struct BookForm {
    var date: Date = Calendar.current.startOfDay(for: Env.now)
    var hour: Int = 2
    var minute: Int = 0
    var period: String = "PM"
    var duration: String = "1h"

    /// 24-hour view of hour + period, which is how they are stored. Setting it keeps the period right.
    var hour24: Int {
        get { period == "PM" ? (hour == 12 ? 12 : hour + 12) : (hour == 12 ? 0 : hour) }
        set {
            period = newValue >= 12 ? "PM" : "AM"
            hour = newValue % 12 == 0 ? 12 : newValue % 12
        }
    }

    init(duration: String = "1h") {
        self.date = Calendar.current.startOfDay(for: Env.now)
        self.duration = duration
    }
}

struct WaitForm {
    var name: String = ""
    var note: String = ""
    var followUpDate: String = ""
}

struct CatForm {
    var name: String = ""
    var color: String = "#3D5AFE"
}

// MARK: - AppStore

enum TaskSort: String, CaseIterable {
    case priority = "Priority"
    case dueTime = "Due time"
    case scheduledDate = "Scheduled date"
    case dateAdded = "Date added"

    var label: LocalizedStringKey {
        switch self {
        case .priority: "Priority"
        case .dueTime: "Due time"
        case .scheduledDate: "Scheduled date"
        case .dateAdded: "Date added"
        }
    }
}

@MainActor
@Observable
final class AppStore {

    // Used by the Darwin notification callback (no captures allowed in @convention(c)).
    nonisolated(unsafe) private static weak var instance: AppStore?
    private static let siriNotificationName = "com.johnnassar.GiGi.siriTaskAdded" as CFString

    // MARK: Data
    var tasks: [GTask]
    var categories: [GCategory]
    var darkMode: Bool
    var nextId: Int
    var nextCatId: Int

    // Settings
    var lapsedAlert: Bool
    var morningSummary: Bool
    var morningHour: Int    // 0-23
    var morningMinute: Int  // 0-59
    var weeklyStats: Bool
    var weeklyDay: Int      // 1=Sun … 7=Sat
    var weeklyHour: Int     // 0-23
    var weeklyMinute: Int   // 0-59
    var colorfulCards: Bool
    var widgetShowsNames: Bool   // this device only, not synced
    var calSync: Bool
    var defaultDuration: String
    var defaultPriority: Priority
    var defaultTaskSort: TaskSort
    var defaultCategory: String

    // MARK: Navigation
    var selectedTab: AppTab = .tasks
    var selectedTaskId: Int? = nil
    var showDetail: Bool = false
    var celebration: Celebration? = nil

    // MARK: Sheets
    var showAddTask: Bool = false
    var showBookTime: Bool = false
    var showWaitingSheet: Bool = false
    var showNudgeSheet: Bool = false
    var showCategorySheet: Bool = false

    // MARK: Forms
    var addForm: AddForm = AddForm()
    var bookForm: BookForm = BookForm()
    var waitForm: WaitForm = WaitForm()
    var catForm: CatForm = CatForm()
    var editingCategoryId: Int? = nil

    // MARK: Getting Started
    var showWelcome: Bool

    // MARK: Calendar
    var calendarAddDay: Date? = nil   // set while adding from the calendar: the day to book it on
    var calDay: Int = CalDay.today   // see CalDay
    @ObservationIgnored private var lastDay = CalDay.today
    var calDrawerOpen: Bool = false

    // MARK: History
    var historySubTab: HistorySubTab = .completed
    var insightsPeriod: InsightsPeriod = .thisWeek

    // MARK: Services
    private let calendarSvc = CalendarSyncService()
    private let notifSvc = NotificationService()

    // MARK: Swipe
    var swipedTaskId: Int? = nil

    @ObservationIgnored private var saveSideEffectsTask: Task<Void, Never>?
    @ObservationIgnored private var renamedIds: Set<Int> = []   // calendar events to rename at the next save

    /// Whether this device last saw an active GiGi Pro. Kept in storage because Siri and background
    /// refreshes run without SubscriptionStore. nil until the App Store has answered once.
    private var isPro: Bool? { sharedDefaults.object(forKey: "gigi.isPro") as? Bool }
    var isProForReminders: Bool { isPro == true }

    // MARK: Lapsed
    var dismissedLapseIds: [Int] = []

    // MARK: Colors
    var C: GColors { darkMode ? .dark : .light }

    // MARK: Init
    init() {
        AppStore.migrateToSharedDefaultsIfNeeded()
        AppStore.mergeKVStoreIntoDefaults()
        let ud = sharedDefaults
        let decoder = JSONDecoder()

        if let d = ud.data(forKey: "gigi.tasks"),
           let v = try? decoder.decode([GTask].self, from: d) {
            tasks = v
        } else {
            // New install. Another device's tasks may still be on their way from iCloud, so number new
            // tasks from the clock: a merge keeps iCloud's copy when two tasks share an ID.
            tasks = []
            ud.set(Env.now.timeIntervalSince1970, forKey: "gigi.installedAt")
            ud.set(true, forKey: "gigi.needsWelcome")
            ud.set(max(ud.integer(forKey: "gigi.nextId"), Int(Env.now.timeIntervalSince1970)), forKey: "gigi.nextId")
        }
        showWelcome = ud.bool(forKey: "gigi.needsWelcome")

        if let d = ud.data(forKey: "gigi.categories"),
           let v = try? decoder.decode([GCategory].self, from: d) {
            categories = v
        } else {
            categories = AppStore.starterCategories
        }

        darkMode = ud.bool(forKey: "gigi.darkMode")
        lapsedAlert = ud.object(forKey: "gigi.lapsedAlert") as? Bool ?? true
        morningSummary = ud.object(forKey: "gigi.morningSummary") as? Bool ?? true
        morningHour = ud.object(forKey: "gigi.morningHour") as? Int ?? 8
        morningMinute = ud.object(forKey: "gigi.morningMinute") as? Int ?? 0
        weeklyStats = ud.object(forKey: "gigi.weeklyStats") as? Bool ?? true
        weeklyDay = ud.object(forKey: "gigi.weeklyDay") as? Int ?? 1
        weeklyHour = ud.object(forKey: "gigi.weeklyHour") as? Int ?? 18
        weeklyMinute = ud.object(forKey: "gigi.weeklyMinute") as? Int ?? 0
        colorfulCards = ud.object(forKey: "gigi.colorfulCards") as? Bool ?? true
        widgetShowsNames = ud.object(forKey: "gigi.widgetShowsNames") as? Bool ?? true
        calSync = ud.object(forKey: "gigi.calSync") as? Bool ?? true
        defaultDuration = ud.string(forKey: "gigi.defaultDuration") ?? "30m"
        defaultPriority = Priority(rawValue: ud.string(forKey: "gigi.defaultPriority") ?? "") ?? .medium
        defaultTaskSort = TaskSort(rawValue: ud.string(forKey: "gigi.defaultTaskSort") ?? "") ?? .priority
        defaultCategory = ud.string(forKey: "gigi.defaultCategory") ?? ""
        nextId = max(11, ud.integer(forKey: "gigi.nextId"))
        nextCatId = max(6, ud.integer(forKey: "gigi.nextCatId"))
        if calSync && calendarSvc.isDenied { calSync = false }
        autoUpdateAges()
        setupKVStoreSync()
        refreshReminders() // Tasks may have been booked or finished on another device since last time.
        AppStore.instance = self
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async { AppStore.instance?.reloadTasksFromUserDefaults() }
            },
            AppStore.siriNotificationName, nil, .deliverImmediately
        )
    }

    // One-time migration from UserDefaults.standard to shared App Group container.
    // Runs silently on first launch after updating.
    private static func migrateToSharedDefaultsIfNeeded() {
        let migrationKey = "gigi.migratedToAppGroup"
        guard !sharedDefaults.bool(forKey: migrationKey) else { return }
        let std = UserDefaults.standard
        let keys = ["gigi.tasks", "gigi.categories", "gigi.darkMode", "gigi.lapsedAlert",
                    "gigi.morningSummary", "gigi.morningHour", "gigi.morningMinute",
                    "gigi.colorfulCards", "gigi.calSync", "gigi.defaultDuration",
                    "gigi.defaultPriority", "gigi.nextId", "gigi.nextCatId"]
        for key in keys {
            if let val = std.object(forKey: key) {
                sharedDefaults.set(val, forKey: key)
            }
        }
        sharedDefaults.set(true, forKey: migrationKey)
    }

    // MARK: Persistence
    func save() {
        let ud = sharedDefaults
        let encoder = JSONEncoder()

        // Absorb any tasks written to sharedDefaults by an AppIntent (Siri/Shortcuts)
        // while this process was running. AppIntents run in-process and write directly
        // to sharedDefaults without going through AppStore, so a plain save() would
        // overwrite their work. Merging first ensures they survive.
        if let d = ud.data(forKey: "gigi.tasks"),
           let stored = try? JSONDecoder().decode([GTask].self, from: d) {
            let inMemoryIds = Set(tasks.map { $0.id })
            let external = stored.filter { !inMemoryIds.contains($0.id) && $0.id >= 11 }
            if !external.isEmpty {
                tasks.append(contentsOf: external)
                nextId = max(nextId, (stored.map { $0.id }.max() ?? 0) + 1)
            }
        }

        if let d = try? encoder.encode(tasks) { ud.set(d, forKey: "gigi.tasks") }
        // Note what the user changed, so checking iCloud before it's sent can't undo it.
        var unsent = AppStore.unsentKeys
        let storedCategories = ud.data(forKey: "gigi.categories")
            .flatMap { try? JSONDecoder().decode([GCategory].self, from: $0) } ?? AppStore.starterCategories
        if storedCategories != categories { unsent.insert("gigi.categories") }
        if let d = try? encoder.encode(categories) { ud.set(d, forKey: "gigi.categories") }
        for (key, value) in syncedSettings {
            if (ud.object(forKey: key) as? NSObject ?? AppStore.defaultSettings[key]) != value { unsent.insert(key) }
            ud.set(value, forKey: key)
        }
        AppStore.unsentKeys = unsent
        ud.set(widgetShowsNames, forKey: "gigi.widgetShowsNames")
        ud.set(calSync, forKey: "gigi.calSync")
        ud.set(nextId, forKey: "gigi.nextId")
        ud.set(nextCatId, forKey: "gigi.nextCatId")
        updateWidget()
        // Debounce badge update, notification scheduling, and iCloud push —
        // these are expensive and don't need to block each user interaction.
        saveSideEffectsTask?.cancel()
        saveSideEffectsTask = Task {
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            runSaveSideEffects()
        }
    }

    private func runSaveSideEffects() {
        saveSideEffectsTask = nil
        updateBadge()
        renameCalendarEvents()
        pushToKVStore()
        refreshReminders()
        GiGiShortcuts.updateAppShortcutParameters()
    }

    /// Does the delayed part of save() now. The system can suspend or end the app once it's in the background.
    func flushPendingSave() {
        guard let pending = saveSideEffectsTask else { return }
        pending.cancel()
        runSaveSideEffects()
    }

    func updateBadge() {
        notifSvc.setBadge(tasksAlertCount)
    }

    func reloadTasksFromUserDefaults() {
        let ud = sharedDefaults
        guard let d = ud.data(forKey: "gigi.tasks"),
              let decoded = try? JSONDecoder().decode([GTask].self, from: d) else { return }
        if decoded != tasks { tasks = decoded }
        nextId = max(nextId, ud.integer(forKey: "gigi.nextId"))
        updateWidget()
    }

    /// Picks up other devices' changes and moves on to the new day if there is one.
    /// Runs whenever GiGi comes to the front, and every minute while it's open.
    func syncFromCloud() {
        let before = tasks
        AppStore.mergeKVStoreIntoDefaults()
        loadFromDefaults()
        autoUpdateAges()
        let today = CalDay.today
        if today != lastDay {
            if calDay == lastDay { calDay = today }
            lastDay = today
        }
        if tasks != before { refreshReminders() }
    }

    /// Call when the App Store says whether GiGi Pro is active.
    func setPro(_ pro: Bool) {
        guard isPro != pro else { return }
        sharedDefaults.set(pro, forKey: "gigi.isPro")
        refreshReminders()
    }

    // MARK: Getting Started

    func finishWelcome(firstTask: String?) {
        if let firstTask { quickAdd(title: firstTask) }
        sharedDefaults.set(false, forKey: "gigi.needsWelcome")
        selectedTab = .tasks
        withAnimation { showWelcome = false }
    }

    // MARK: Siri & Shortcuts

    /// The running store, or a fresh one if the system launched us only to run an intent.
    static func forIntent() -> AppStore {
        guard let store = instance else {
            let store = AppStore()
            intentStore = store
            return store
        }
        store.syncFromCloud()
        return store
    }
    private static var intentStore: AppStore?

    /// Picks up changes from other devices and passes them to the widget.
    /// iCloud only starts downloading once we're awake, so wait for new data before the system suspends us again.
    /// A refresh gets about 30 seconds in all.
    static func refreshInBackground() async {
        let store = instance ?? forIntent()
        let kvs = Env.cloud
        kvs.synchronize()
        let before = kvs.data(forKey: "gigi.tasks")
        for _ in 0..<20 where kvs.data(forKey: "gigi.tasks") == before {
            do { try await Task.sleep(for: .seconds(1)) } catch { break }
        }
        store.syncFromCloud()
        store.flushPendingSave()
        store.setPro(await SubscriptionStore.hasActivePlan()) // It may have started or run out since GiGi was open.
        store.refreshReminders() // Each morning's text depends on what's booked by then.
    }

    /// The system can suspend us as soon as an intent returns, so don't wait for save()'s debounce.
    /// iCloud is only written if it already holds tasks. If it holds none yet, pushing could replace tasks
    /// that another device has and this one hasn't received.
    func finishIntent() {
        saveSideEffectsTask?.cancel()
        saveSideEffectsTask = nil
        updateBadge()
        refreshReminders()
        if Env.cloud.object(forKey: "gigi.tasks") != nil { pushToKVStore() }
    }

    @discardableResult
    func quickAdd(title: String) -> GTask {
        let task = GTask(
            id: takeTaskId(), title: title, priority: defaultPriority, state: .unscheduled, age: 0,
            category: defaultCategory, notes: "", waitingDays: 0, duration: defaultDuration,
            createdDate: CalDay.iso(CalDay.today), modifiedAt: Env.now.timeIntervalSince1970
        )
        tasks.append(task)
        save()
        return task
    }

    /// Books a task at the next quarter hour from `date`. Returns the start time and any clash,
    /// or nil if the time has passed.
    func schedule(_ id: Int, at date: Date) -> (start: Date, conflict: GTask?)? {
        let quarter: TimeInterval = 15 * 60
        let start = Date(timeIntervalSinceReferenceDate:
            (date.timeIntervalSinceReferenceDate / quarter).rounded(.up) * quarter)
        guard start > Env.now, let task = tasks.first(where: { $0.id == id }) else { return nil }
        let cal = Calendar.current
        let draft = bookForm
        defer { bookForm = draft }
        var form = BookForm(duration: task.duration ?? defaultDuration)
        form.date = cal.startOfDay(for: start)
        form.hour24 = cal.component(.hour, from: start)
        form.minute = cal.component(.minute, from: start)
        bookForm = form
        let conflict = conflictingTask(hour: form.hour, minute: form.minute, period: form.period,
                                       duration: form.duration, excludeId: id)
        bookTask(id, asksForCalendar: false)
        return (start, conflict)
    }

    /// Numbers new tasks from the clock, in milliseconds. Counting up gave tasks added on two devices at
    /// about the same time one number, and the merge then kept only one of them.
    private func takeTaskId() -> Int {
        let id = max(nextId, Int(Env.now.timeIntervalSince1970 * 1000))
        nextId = id + 1
        return id
    }

    // MARK: iCloud Key-Value Sync

    // Calendar Sync isn't here: calendar access is given to each device separately, and refusing it on
    // one must not turn it off on the others.
    private static let defaultSettings: [String: NSObject] = [
        "gigi.darkMode": false as NSNumber, "gigi.lapsedAlert": true as NSNumber,
        "gigi.morningSummary": true as NSNumber, "gigi.morningHour": 8 as NSNumber, "gigi.morningMinute": 0 as NSNumber,
        "gigi.weeklyStats": true as NSNumber, "gigi.weeklyDay": 1 as NSNumber,
        "gigi.weeklyHour": 18 as NSNumber, "gigi.weeklyMinute": 0 as NSNumber,
        "gigi.colorfulCards": true as NSNumber, "gigi.defaultDuration": "30m" as NSString,
        "gigi.defaultPriority": Priority.medium.rawValue as NSString,
        "gigi.defaultTaskSort": TaskSort.priority.rawValue as NSString, "gigi.defaultCategory": "" as NSString
    ]

    private var syncedSettings: [String: NSObject] {
        [
            "gigi.darkMode": darkMode as NSNumber, "gigi.lapsedAlert": lapsedAlert as NSNumber,
            "gigi.morningSummary": morningSummary as NSNumber, "gigi.morningHour": morningHour as NSNumber,
            "gigi.morningMinute": morningMinute as NSNumber, "gigi.weeklyStats": weeklyStats as NSNumber,
            "gigi.weeklyDay": weeklyDay as NSNumber, "gigi.weeklyHour": weeklyHour as NSNumber,
            "gigi.weeklyMinute": weeklyMinute as NSNumber, "gigi.colorfulCards": colorfulCards as NSNumber,
            "gigi.defaultDuration": defaultDuration as NSString, "gigi.defaultPriority": defaultPriority.rawValue as NSString,
            "gigi.defaultTaskSort": defaultTaskSort.rawValue as NSString, "gigi.defaultCategory": defaultCategory as NSString
        ]
    }

    /// Settings (and "gigi.categories") changed here but not yet sent to iCloud.
    private static var unsentKeys: Set<String> {
        get { Set(sharedDefaults.stringArray(forKey: "gigi.unsentKeys") ?? []) }
        set { sharedDefaults.set(newValue.sorted(), forKey: "gigi.unsentKeys") }
    }

    static func mergeKVStoreIntoDefaults() {
        let kvs = Env.cloud
        kvs.synchronize()
        let ud = sharedDefaults
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()

        let kvNextId = Int(kvs.longLong(forKey: "gigi.nextId"))

        // Tasks: the copy changed last wins; local-only tasks are kept. See TaskMerge.
        if kvs.object(forKey: "gigi.tasks") != nil {
            let icloudTasks = kvs.data(forKey: "gigi.tasks")
                .flatMap { try? decoder.decode([GTask].self, from: $0) } ?? []
            let localTasks = ud.data(forKey: "gigi.tasks")
                .flatMap { try? decoder.decode([GTask].self, from: $0) } ?? []
            let merged = TaskMerge.merge(local: localTasks, cloud: icloudTasks, keepLocalOnTie: false)
            if let d = try? encoder.encode(merged) { ud.set(d, forKey: "gigi.tasks") }
            ud.set(max(ud.integer(forKey: "gigi.nextId"), kvNextId), forKey: "gigi.nextId")
        }

        // Categories and settings: iCloud wins, except for changes made here that it hasn't been sent.
        let unsent = unsentKeys
        if !unsent.contains("gigi.categories"), let d = kvs.data(forKey: "gigi.categories") {
            ud.set(d, forKey: "gigi.categories")
        }
        let kvNextCatId = Int(kvs.longLong(forKey: "gigi.nextCatId"))
        if kvNextCatId > 0 {
            ud.set(max(ud.integer(forKey: "gigi.nextCatId"), kvNextCatId), forKey: "gigi.nextCatId")
        }
        for (key, standard) in defaultSettings where !unsent.contains(key) {
            guard let value = kvs.object(forKey: key) as? NSObject,
                  (value is NSString) == (standard is NSString) else { continue }
            ud.set(value, forKey: key)
        }
    }

    private func pushToKVStore() {
        // nextId > 11 means at least one real task exists or was created here.
        // If nextId == 11 we only have sample data — don't overwrite iCloud.
        guard nextId > 11 else { return }
        let kvs = Env.cloud
        let ud = sharedDefaults
        // iCloud looks empty. On a new install that may only mean it hasn't arrived yet, and pushing now
        // could replace everything the user has on their other devices. Give it time first.
        if kvs.object(forKey: "gigi.tasks") == nil {
            let age = Env.now.timeIntervalSince1970 - ud.double(forKey: "gigi.installedAt")
            guard !tasks.isEmpty, age > 600 else { return }
        }
        // Another device may have changed tasks since we last read iCloud. Send the combined list, not just ours.
        if let cloud = AppStore.cloudTasks() {
            tasks = TaskMerge.merge(local: tasks, cloud: cloud, keepLocalOnTie: true)
            if let d = try? JSONEncoder().encode(tasks) { ud.set(d, forKey: "gigi.tasks") }
            updateWidget()
        }
        if let d = ud.data(forKey: "gigi.tasks") { kvs.set(d, forKey: "gigi.tasks") }
        // Only what changed here. Sending everything would put back old values for the rest.
        let unsent = AppStore.unsentKeys
        for key in AppStore.defaultSettings.keys.sorted() + ["gigi.categories"]
        where unsent.contains(key) || kvs.object(forKey: key) == nil {
            if let value = ud.object(forKey: key) { kvs.set(value, forKey: key) }
        }
        AppStore.unsentKeys = []
        kvs.set(Int64(ud.integer(forKey: "gigi.nextId")), forKey: "gigi.nextId")
        kvs.set(Int64(ud.integer(forKey: "gigi.nextCatId")), forKey: "gigi.nextCatId")
        kvs.synchronize()
    }

    private static func cloudTasks() -> [GTask]? {
        Env.cloud.data(forKey: "gigi.tasks")
            .flatMap { try? JSONDecoder().decode([GTask].self, from: $0) }
    }

    private func setupKVStoreSync() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let reason = notification.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int ?? -1
            if reason == NSUbiquitousKeyValueStoreQuotaViolationChange { return }
            MainActor.assumeIsolated {
                self.syncFromCloud()
                // An out-of-date device can replace iCloud's list. Put back anything newer that we have.
                if let cloud = AppStore.cloudTasks(), TaskMerge.hasNews(local: self.tasks, cloud: cloud) {
                    self.pushToKVStore()
                }
            }
        }
    }

    private func loadFromDefaults() {
        let ud = sharedDefaults
        if let v = ud.data(forKey: "gigi.categories").flatMap({ try? JSONDecoder().decode([GCategory].self, from: $0) }),
           v != categories {
            categories = v
        }
        darkMode = ud.bool(forKey: "gigi.darkMode")
        lapsedAlert = ud.object(forKey: "gigi.lapsedAlert") as? Bool ?? true
        morningSummary = ud.object(forKey: "gigi.morningSummary") as? Bool ?? true
        morningHour = ud.object(forKey: "gigi.morningHour") as? Int ?? 8
        morningMinute = ud.object(forKey: "gigi.morningMinute") as? Int ?? 0
        weeklyStats = ud.object(forKey: "gigi.weeklyStats") as? Bool ?? true
        weeklyDay = ud.object(forKey: "gigi.weeklyDay") as? Int ?? 1
        weeklyHour = ud.object(forKey: "gigi.weeklyHour") as? Int ?? 18
        weeklyMinute = ud.object(forKey: "gigi.weeklyMinute") as? Int ?? 0
        colorfulCards = ud.object(forKey: "gigi.colorfulCards") as? Bool ?? true
        defaultDuration = ud.string(forKey: "gigi.defaultDuration") ?? "30m"
        defaultPriority = Priority(rawValue: ud.string(forKey: "gigi.defaultPriority") ?? "") ?? .medium
        defaultTaskSort = TaskSort(rawValue: ud.string(forKey: "gigi.defaultTaskSort") ?? "") ?? .priority
        defaultCategory = ud.string(forKey: "gigi.defaultCategory") ?? ""
        nextCatId = max(nextCatId, ud.integer(forKey: "gigi.nextCatId"))
        reloadTasksFromUserDefaults()
    }

    /// Updates ages, and moves sessions left unfinished on an earlier day to the same time today.
    func autoUpdateAges() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Env.now)
        let isoFmt = ISO8601DateFormatter.localDate()
        func days(since iso: String?, until end: Date = today) -> Int? {
            guard let iso, let d = isoFmt.date(from: iso) else { return nil }
            return max(0, cal.dateComponents([.day], from: d, to: end).day ?? 0)
        }
        var changed = false
        for i in tasks.indices {
            // A finished task stops ageing. Stars and average days are worked out from its age.
            let until: Date? = switch tasks[i].state {
            case .completed: tasks[i].completedDateLabel.flatMap(isoFmt.date(from:))
            case .deleted: tasks[i].deletedDateLabel.flatMap(isoFmt.date(from:))
            default: today
            }
            if let until, let n = days(since: tasks[i].createdDate, until: until), tasks[i].age != n {
                tasks[i].age = n; changed = true
            }
            if tasks[i].state == .waiting, let n = days(since: tasks[i].waitingSince), tasks[i].waitingDays != n {
                tasks[i].waitingDays = n; changed = true
            }
            // One that ran past midnight ended today, so the "session ended" prompt handles it instead.
            if tasks[i].state == .booked, let bd = tasks[i].bookedDate, let day = isoFmt.date(from: bd), day < today,
               endDate(of: tasks[i]).map({ $0 < today }) ?? true {
                let oldStart = startDate(of: tasks[i])
                tasks[i].bookedDate = isoFmt.string(from: today)
                tasks[i].autoRolled = true
                tasks[i].carriedDays = (tasks[i].carriedDays ?? 0) + (cal.dateComponents([.day], from: day, to: today).day ?? 0)
                changed = true
                if tasks[i].calendarEventId != nil, let oldStart, let newStart = startDate(of: tasks[i]) {
                    calendarSvc.moveEvent(id: tasks[i].calendarEventId, title: tasks[i].title, from: oldStart, to: newStart)
                }
            }
        }
        if changed { save() }
    }

    // MARK: Computed
    /// When the session ends, which can be the day after it's booked for.
    func endDate(of task: GTask) -> Date? {
        guard task.endTime != nil, let start = startDate(of: task) else { return nil }
        return start.addingTimeInterval(Double(endTimeMinutes(task) - timeToMinutes(task.startTime, task.period)) * 60)
    }

    /// The session has ended and the task is still open.
    func isLapsed(_ task: GTask) -> Bool {
        guard task.state == .booked, let end = endDate(of: task) else { return false }
        return end <= Env.now
    }

    /// The task to ask "did you finish it?" about.
    var lapsedTask: GTask? {
        guard lapsedAlert else { return nil }
        let today = Calendar.current.startOfDay(for: Env.now)
        return tasks.first { t in
            isLapsed(t) && !dismissedLapseIds.contains(t.id) && (endDate(of: t) ?? .distantPast) >= today
        }
    }

    var waitingTasks: [GTask] { tasks.filter { $0.state == .waiting } }
    var hasOverdueWaiting: Bool { waitingTasks.contains { isFollowUpDue($0) } }
    /// Ended unfinished, or carried over from an earlier day (whatever its new time is).
    var lapsedTasks: [GTask] {
        soonestFirst(tasks.filter { $0.state == .booked && ($0.autoRolled == true || isLapsed($0)) })
    }
    var scheduledTasks: [GTask] {
        soonestFirst(tasks.filter { $0.state == .booked && $0.autoRolled != true && !isLapsed($0) })
    }
    private func soonestFirst(_ list: [GTask]) -> [GTask] {
        let today = CalDay.iso(CalDay.today)
        func key(_ t: GTask) -> (String, Int) { (t.bookedDate ?? today, timeToMinutes(t.startTime, t.period)) }
        return list.sorted { key($0) < key($1) }
    }
    var todaysScheduledTasks: [GTask] {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        let todayStr = isoFmt.string(from: Env.now)
        return tasks.filter { t in
            guard t.state == .booked else { return false }
            if let bd = t.bookedDate { return bd == todayStr }
            return true
        }
        .sorted { timeToMinutes($0.startTime, $0.period) < timeToMinutes($1.startTime, $1.period) }
    }
    var unscheduledTasks: [GTask] {
        let order: [Priority: Int] = [.high: 0, .medium: 1, .low: 2]
        return tasks.filter { $0.state == .unscheduled }
            .sorted { a, b in
                let pa = order[a.priority] ?? 1, pb = order[b.priority] ?? 1
                return pa != pb ? pa < pb : a.age > b.age
            }
    }
    var completedTasks: [GTask] { tasks.filter { $0.state == .completed } }
    var deletedTasks: [GTask] { tasks.filter { $0.state == .deleted } }

    /// For the History screen, latest first.
    var completedHistory: [GTask] {
        let f = DateFormatter(); f.timeStyle = .short
        func timeOfDay(_ stamp: Double) -> Int {
            let c = Calendar.current.dateComponents([.hour, .minute, .second], from: Date(timeIntervalSince1970: stamp))
            return (c.hour ?? 0) * 3600 + (c.minute ?? 0) * 60 + (c.second ?? 0)
        }
        return completedTasks
            .map { (task: $0, day: historyDay($0.completedDateLabel),
                    time: $0.completedAt.map(timeOfDay)
                        ?? $0.completedTime.flatMap(f.date(from:)).map { timeOfDay($0.timeIntervalSince1970) } ?? -1,
                    changed: $0.modifiedAt ?? 0) }
            .sorted { ($0.day, $0.time, $0.changed) > ($1.day, $1.time, $1.changed) }
            .map(\.task)
    }
    var deletedHistory: [GTask] {
        deletedTasks.sorted {
            (historyDay($0.deletedDateLabel), $0.modifiedAt ?? 0) > (historyDay($1.deletedDateLabel), $1.modifiedAt ?? 0)
        }
    }
    /// Old sample tasks hold a word such as "Yesterday" in place of a date. They sort last.
    private func historyDay(_ label: String?) -> String {
        guard let label, label.first?.isNumber == true else { return "" }
        return label
    }

    func isFollowUpDue(_ task: GTask) -> Bool {
        guard let s = task.followUpDate else { return false }
        let f = ISO8601DateFormatter.localDate()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        guard let d = f.date(from: s) else { return false }
        return d <= Calendar.current.startOfDay(for: Env.now)
    }

    var tasksAlertCount: Int {
        lapsedTasks.count + waitingTasks.filter { isFollowUpDue($0) }.count
    }

    func timeToMinutes(_ time: String?, _ period: String?) -> Int {
        guard let t = time else { return 0 }
        let p = t.split(separator: ":").compactMap { Int($0) }
        var h = p.first ?? 0; let m = p.dropFirst().first ?? 0
        if period == "PM" && h != 12 { h += 12 }
        if period == "AM" && h == 12 { h = 0 }
        return h * 60 + m
    }

    // End time uses the start period, which is wrong when the task crosses AM/PM noon boundary.
    // e.g. 11:30 AM + 1h stores endTime="12:30", period="AM" → timeToMinutes gives 30 (midnight).
    // Fix: if computed end < start, the end crossed a 12h boundary — add 12*60.
    func endTimeMinutes(_ task: GTask) -> Int {
        let start = timeToMinutes(task.startTime, task.period)
        let end = timeToMinutes(task.endTime, task.period)
        return end < start ? end + 12 * 60 : end
    }

    func startTimeLabel(_ task: GTask) -> String? {
        guard task.startTime != nil, task.period != nil else { return nil }
        return ClockTime.label(timeToMinutes(task.startTime, task.period))
    }

    func timeRangeLabel(_ task: GTask, separator: String = " – ") -> String? {
        guard task.startTime != nil, task.period != nil, task.endTime != nil else { return nil }
        return ClockTime.range(timeToMinutes(task.startTime, task.period), endTimeMinutes(task), separator: separator)
    }

    func categoryColor(_ name: String) -> Color {
        Color(hex: categories.first(where: { $0.name == name })?.color ?? "#9494AA")
    }

    func selectedTask() -> GTask? {
        guard let id = selectedTaskId else { return nil }
        return tasks.first(where: { $0.id == id })
    }

    // MARK: Mutation Helper
    private func update(_ id: Int, _ fn: (inout GTask) -> Void) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        var changed = tasks[i]
        fn(&changed)
        // Fields can report an edit that changes nothing. Stamping it could beat a real change made elsewhere.
        guard changed != tasks[i] else { return }
        tasks[i] = changed
        tasks[i].modifiedAt = Env.now.timeIntervalSince1970
        save()
    }

    // MARK: Navigation
    /// `day` is set when adding from the calendar, which goes on to booking a time that day.
    func openAddTask(on day: Date? = nil) {
        calendarAddDay = day
        addForm = AddForm()
        addForm.category = defaultCategory
        addForm.priority = defaultPriority
        addForm.duration = defaultDuration
        showAddTask = true
    }

    func openTask(_ id: Int) {
        swipedTaskId = nil
        selectedTaskId = id
        showDetail = true
    }

    func goBack() {
        showDetail = false
        selectedTaskId = nil
        showBookTime = false
        showWaitingSheet = false
        showNudgeSheet = false
    }

    func switchTab(_ tab: AppTab) {
        selectedTab = tab
        showDetail = false
        selectedTaskId = nil
        showAddTask = false
        showBookTime = false
        showWaitingSheet = false
        showNudgeSheet = false
        swipedTaskId = nil
        calDrawerOpen = false
    }

    // MARK: Task Actions
    func completeTask(_ id: Int) {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        let completing = tasks.first(where: { $0.id == id })
        if let task = completing { removeCalendarEvent(for: task) }
        notifSvc.cancelReminders(taskId: id)
        update(id) { t in
            t.state = .completed
            t.completedAt = Env.now.timeIntervalSince1970
            t.completedTime = ClockTime.label(Env.now)
            t.completedDateLabel = isoFmt.string(from: Env.now)
            t.calendarEventId = nil
        }
        if showDetail && selectedTaskId == id { goBack() }
        swipedTaskId = nil
        dismissedLapseIds.append(id)
        if let completing { celebrateCompletion(of: completing) }
    }

    func deleteTask(_ id: Int) {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        if let task = tasks.first(where: { $0.id == id }) { removeCalendarEvent(for: task) }
        notifSvc.cancelReminders(taskId: id)
        update(id) { t in
            t.state = .deleted
            t.deletedDateLabel = isoFmt.string(from: Env.now)
            t.calendarEventId = nil
        }
        if showDetail && selectedTaskId == id { goBack() }
        swipedTaskId = nil
    }

    func restoreTask(_ id: Int) {
        update(id) { t in
            t.state = .unscheduled
            t.completedAt = nil
            t.completedTime = nil
            t.completedDateLabel = nil
            t.deletedDateLabel = nil
            t.carriedDays = nil
            Self.clearBooking(&t)
            Self.clearWaiting(&t)
        }
        dismissedLapseIds.removeAll { $0 == id }
    }

    private static func clearBooking(_ t: inout GTask) {
        t.startTime = nil
        t.endTime = nil
        t.period = nil
        t.bookedDate = nil
        t.calendarEventId = nil
        t.autoRolled = nil
    }

    private static func clearWaiting(_ t: inout GTask) {
        t.waitingOn = nil
        t.waitingNote = nil
        t.followUpDate = nil
        t.waitingSince = nil
        t.waitingDays = 0
    }

    /// "Got It": back to its booked time if that's still ahead, otherwise unscheduled.
    func unblockTask(_ id: Int) {
        update(id) { t in
            if let end = endDate(of: t), end > Env.now {
                t.state = .booked
            } else {
                t.state = .unscheduled
                Self.clearBooking(&t)
            }
            Self.clearWaiting(&t)
        }
        if let task = tasks.first(where: { $0.id == id }), task.state == .booked { addCalendarEvent(for: task) }
        goBack()
    }

    func extendFollowUp(_ id: Int, to date: Date) {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]; isoFmt.timeZone = .current
        let dateStr = isoFmt.string(from: date)
        update(id) { t in
            t.followUpDate = dateStr
        }
    }

    /// Moves a session that ended unfinished to tomorrow at the same time. It stays in the
    /// Lapsed list (autoRolled) until it's completed or rescheduled.
    func carryForward(_ id: Int) {
        let cal = Calendar.current
        guard let task = tasks.first(where: { $0.id == id }),
              let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Env.now)) else { return }
        removeCalendarEvent(for: task)
        let isoFmt = ISO8601DateFormatter.localDate()
        let from = task.bookedDate.flatMap(isoFmt.date(from:)) ?? cal.startOfDay(for: Env.now)
        update(id) { t in
            t.state = .booked
            t.carriedDays = (t.carriedDays ?? 0) + (cal.dateComponents([.day], from: from, to: tomorrow).day ?? 0)
            t.bookedDate = isoFmt.string(from: tomorrow)
            t.calendarEventId = nil
            t.autoRolled = true
        }
        // Ask again when tomorrow's session ends.
        dismissedLapseIds.removeAll { $0 == id }

        if let moved = tasks.first(where: { $0.id == id }) { addCalendarEvent(for: moved) }
    }

    func dismissLapse(_ id: Int) {
        dismissedLapseIds.append(id)
    }

    func updatePriority(_ id: Int, _ p: Priority) {
        update(id) { $0.priority = p }
    }

    func updateCategory(_ id: Int, _ category: String) {
        update(id) { $0.category = category }
    }

    /// `deadline` is a date such as "2026-12-31", or empty for none.
    func updateDeadline(_ id: Int, _ deadline: String) {
        update(id) { $0.deadline = deadline.isEmpty ? nil : deadline }
    }

    /// A booked session keeps its start, and ends sooner or later.
    func updateDuration(_ id: Int, _ duration: String) {
        guard let old = tasks.first(where: { $0.id == id }), old.duration != duration else { return }
        let onCalendar = old.calendarEventId != nil
        if onCalendar { removeCalendarEvent(for: old) }
        update(id) { t in
            t.duration = duration
            if t.startTime != nil, t.endTime != nil {
                t.endTime = Self.storedTime(timeToMinutes(t.startTime, t.period) + Self.minutes(duration))
            }
            t.calendarEventId = nil
        }
        guard let task = tasks.first(where: { $0.id == id }), task.state == .booked else { return }
        if !isLapsed(task) { dismissedLapseIds.removeAll { $0 == id } } // Ask again at the new end.
        if onCalendar { addCalendarEvent(for: task) }
    }

    func updateNotes(_ id: Int, _ notes: String) {
        update(id) { $0.notes = notes }
    }

    func updateTitle(_ id: Int, _ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        update(id) { $0.title = trimmed }
        renamedIds.insert(id)
    }

    func updateMotivation(_ id: Int, _ motivation: String) {
        update(id) { $0.motivation = motivation.isEmpty ? nil : motivation }
    }

    func addTask() {
        let title = addForm.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let isoToday = { let f = ISO8601DateFormatter.localDate(); f.formatOptions = [.withFullDate]; return f.string(from: Env.now) }()
        let t = GTask(
            id: takeTaskId(),
            title: title,
            priority: addForm.priority,
            state: .unscheduled,
            age: 0,
            category: addForm.category,
            notes: addForm.notes,
            motivation: addForm.motivation.isEmpty ? nil : addForm.motivation,
            deadline: addForm.deadline.isEmpty ? nil : addForm.deadline,
            startTime: nil, endTime: nil, period: nil,
            waitingOn: nil, waitingNote: nil, followUpDate: nil,
            waitingDays: 0, completedTime: nil, completedDateLabel: nil, deletedDateLabel: nil,
            duration: addForm.duration,
            createdDate: isoToday,
            modifiedAt: Env.now.timeIntervalSince1970
        )
        tasks.append(t)
        showAddTask = false
        addForm = AddForm()
        addForm.category = defaultCategory
        addForm.priority = defaultPriority
        addForm.duration = defaultDuration
        if let day = calendarAddDay {
            calendarAddDay = nil
            openBookTime(for: t.id, on: day)
        }
        save()
    }

    func moveToWaiting(_ id: Int) {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        let waitingOn = waitForm.name.isEmpty ? String(localized: "Someone") : waitForm.name
        let followUpDateStr = waitForm.followUpDate.isEmpty ? nil : waitForm.followUpDate
        // Its time stays on the task, in case "Got It" comes first, but not on the calendar.
        if let task = tasks.first(where: { $0.id == id }) { removeCalendarEvent(for: task) }
        update(id) { t in
            t.state = .waiting
            t.autoRolled = nil
            t.calendarEventId = nil
            t.waitingOn = waitingOn
            t.waitingNote = waitForm.note.isEmpty ? nil : waitForm.note
            t.followUpDate = followUpDateStr
            t.waitingDays = 0
            t.waitingSince = isoFmt.string(from: Env.now)
        }
        showWaitingSheet = false
        waitForm = WaitForm()
        if showDetail && selectedTaskId == id { goBack() }
    }

    func openBookTime(for id: Int, on day: Date? = nil) {
        selectedTaskId = id
        let task = tasks.first(where: { $0.id == id })
        var form = BookForm(duration: task?.duration ?? defaultDuration)
        if let day {
            form.date = max(day, Calendar.current.startOfDay(for: Env.now))
        } else if let bd = task?.bookedDate {
            let isoFmt = ISO8601DateFormatter.localDate()
            isoFmt.formatOptions = [.withFullDate]
            isoFmt.timeZone = .current
            if let d = isoFmt.date(from: bd) {
                let today = Calendar.current.startOfDay(for: Env.now)
                let booked = Calendar.current.startOfDay(for: d)
                form.date = booked < today ? today : booked
            }
        }
        // Pre-fill time: the existing booked time when rescheduling, else the next quarter hour.
        // A slot that has already passed can't be booked, so it gets the next quarter hour too.
        let cal = Calendar.current, now = Env.now
        var slotIsUsable = false
        if let s = task?.startTime, let p = task?.period {
            let parts = s.split(separator: ":").compactMap { Int($0) }
            if let h = parts.first, let m = parts.dropFirst().first {
                form.period = p; form.hour = h; form.minute = m
                let start = cal.date(bySettingHour: form.hour24, minute: m, second: 0, of: form.date)
                slotIsUsable = start.map { $0 > now } ?? false
            }
        }
        if !slotIsUsable {
            let next = cal.date(byAdding: .minute, value: 15 - cal.component(.minute, from: now) % 15, to: now) ?? now
            if cal.isDateInToday(form.date) { form.date = cal.startOfDay(for: next) } // may cross midnight
            let h = cal.component(.hour, from: next)
            form.period = h >= 12 ? "PM" : "AM"
            form.hour = h % 12 == 0 ? 12 : h % 12
            form.minute = cal.component(.minute, from: next)
        }
        bookForm = form
        showBookTime = true
    }

    func bookTask(_ id: Int, asksForCalendar: Bool = true) {
        let today = Calendar.current.startOfDay(for: Env.now)
        if bookForm.date < today { bookForm.date = today }
        let mins = Self.minutes(bookForm.duration)
        var h24 = bookForm.hour
        if bookForm.period == "PM" && h24 != 12 { h24 += 12 }
        if bookForm.period == "AM" && h24 == 12 { h24 = 0 }
        let startTotal = h24 * 60 + bookForm.minute
        let start = "\(bookForm.hour):\(String(format: "%02d", bookForm.minute))"
        let end = Self.storedTime(startTotal + mins)

        let cal = Calendar.current
        let startDate = cal.date(bySettingHour: h24, minute: bookForm.minute, second: 0,
                                 of: bookForm.date) ?? bookForm.date
        guard startDate >= Env.now else { return }
        // Remove old calendar event if rescheduling
        if let existing = tasks.first(where: { $0.id == id }) { removeCalendarEvent(for: existing) }
        dismissedLapseIds.removeAll { $0 == id } // Ask again when the new session ends.
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        let isoDate = isoFmt.string(from: bookForm.date)

        update(id) { t in
            t.state = .booked
            t.startTime = start
            t.endTime = end
            t.period = bookForm.period
            t.duration = bookForm.duration
            t.bookedDate = isoDate
            t.calendarEventId = nil
            t.autoRolled = nil
        }

        if let task = tasks.first(where: { $0.id == id }) { addCalendarEvent(for: task, asks: asksForCalendar) }
        showBookTime = false
        goBack()
    }

    // MARK: Category Actions
    func saveCategory() {
        let name = catForm.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if let editId = editingCategoryId {
            let oldName = categories.first(where: { $0.id == editId })?.name
            if let i = categories.firstIndex(where: { $0.id == editId }) {
                categories[i].name = name
                categories[i].color = catForm.color
            }
            if let old = oldName, old != name {
                for i in tasks.indices where tasks[i].category == old {
                    tasks[i].category = name
                    tasks[i].modifiedAt = Env.now.timeIntervalSince1970
                }
                if defaultCategory == old { defaultCategory = name }
            }
        } else {
            categories.append(GCategory(id: nextCatId, name: name, color: catForm.color))
            nextCatId += 1
        }
        showCategorySheet = false
        catForm = CatForm()
        editingCategoryId = nil
        save()
    }

    func deleteCategory(_ id: Int) {
        let catName = categories.first(where: { $0.id == id })?.name
        categories.removeAll(where: { $0.id == id })
        if let n = catName {
            for i in tasks.indices where tasks[i].category == n {
                tasks[i].category = ""
                tasks[i].modifiedAt = Env.now.timeIntervalSince1970
            }
            if defaultCategory == n { defaultCategory = "" }
        }
        showCategorySheet = false
        catForm = CatForm()
        editingCategoryId = nil
        save()
    }

    // MARK: Calendar Sync Helpers

    var gigiCalendarName: String { calendarSvc.gigiCalendarName }

    var externalConflictingEvent: EKEvent? {
        guard calSync else { return nil }
        let mins = Self.minutes(bookForm.duration)
        var h = bookForm.hour
        if bookForm.period == "PM" && h != 12 { h += 12 }
        if bookForm.period == "AM" && h == 12 { h = 0 }
        guard let start = Calendar.current.date(
            bySettingHour: h, minute: bookForm.minute, second: 0, of: bookForm.date
        ) else { return nil }
        let end = start.addingTimeInterval(Double(mins) * 60)
        return calendarSvc.externalEventsConflicting(start: start, end: end).first
    }

    var morningTimeLabel: String { ClockTime.label(morningHour * 60 + morningMinute) }

    func requestBadgePermissionIfNeeded() async {
        let status = await notifSvc.authorizationStatus()
        if status == .notDetermined {
            _ = await notifSvc.requestPermission()
        }
        updateBadge()
    }

    func requestCalendarAccessIfNeeded() {
        guard calSync else { return }
        Task {
            let granted = await calendarSvc.requestAccess()
            if !granted { await MainActor.run { calSync = false; save() } }
        }
    }

    /// Replaces the notifications waiting to be sent with what the tasks call for now.
    func refreshReminders() { notifSvc.replaceAll(with: reminders) }

    /// Asks if the user hasn't been asked yet. Returns false if notifications are off for GiGi.
    func requestNotifications() async -> Bool { await notifSvc.requestPermission() }

    func notificationsAreOff() async -> Bool { await notifSvc.authorizationStatus() == .denied }

    /// Puts a booked task on the calendar. The first time, `asks` for access, so it's clear what it's for.
    private func addCalendarEvent(for task: GTask, asks: Bool = false) {
        guard calSync, let start = startDate(of: task), let end = endDate(of: task) else { return }
        if asks && calendarSvc.canAsk {
            Task {
                if await calendarSvc.requestAccess() {
                    if let now = tasks.first(where: { $0.id == task.id }), now.state == .booked { addCalendarEvent(for: now) }
                } else {
                    calSync = false
                    save()
                }
            }
            return
        }
        let mins = Int(end.timeIntervalSince(start) / 60)
        if let eventId = calendarSvc.createEvent(title: task.title, notes: task.notes, startDate: start, durationMins: mins) {
            update(task.id) { $0.calendarEventId = eventId }
        }
    }

    private func renameCalendarEvents() {
        for id in renamedIds {
            guard let t = tasks.first(where: { $0.id == id }), let eventId = t.calendarEventId else { continue }
            calendarSvc.renameEvent(id: eventId, to: t.title)
        }
        renamedIds = []
    }

    private func removeCalendarEvent(for task: GTask) {
        guard task.calendarEventId != nil, let start = startDate(of: task) else { return }
        calendarSvc.deleteEvent(id: task.calendarEventId, title: task.title, start: start)
    }

    static var weekdayNames: [String] { Calendar.current.shortWeekdaySymbols } // From Sunday.

    // MARK: Conflict Detection
    func conflictingTask(hour: Int, minute: Int, period: String, duration: String, excludeId: Int? = nil) -> GTask? {
        let mins = Self.minutes(duration)
        var h = hour
        if period == "PM" && h != 12 { h += 12 }
        if period == "AM" && h == 12 { h = 0 }
        let selStart = h * 60 + minute
        let selEnd = selStart + mins
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]
        let targetDate = isoFmt.string(from: bookForm.date)
        return tasks.first { t in
            guard t.state == .booked, t.id != excludeId else { return false }
            let taskDate = t.bookedDate ?? isoFmt.string(from: Env.now)
            if taskDate != targetDate { return false }
            let es = timeToMinutes(t.startTime, t.period)
            let ee = endTimeMinutes(t)
            return selStart < ee && selEnd > es
        }
    }

    /// Another booked task whose session runs into this one's.
    func overlap(with task: GTask) -> GTask? {
        guard task.state == .booked, let start = startDate(of: task), let end = endDate(of: task) else { return nil }
        return tasks.first { t in
            guard t.id != task.id, t.state == .booked, let s = startDate(of: t), let e = endDate(of: t) else { return false }
            return start < e && end > s
        }
    }

    // MARK: Durations
    static let durations = ["15m", "30m", "45m", "1h", "2h"]
    /// "30m" as people read it in their language.
    static func durationLabel(_ duration: String) -> LocalizedStringKey {
        switch duration {
        case "15m": "15m"
        case "30m": "30m"
        case "45m": "45m"
        case "1h": "1h"
        case "2h": "2h"
        default: "\(duration)"
        }
    }
    static func minutes(_ duration: String) -> Int {
        ["15m": 15, "30m": 30, "45m": 45, "1h": 60, "2h": 120][duration] ?? 60
    }
    /// Minutes since midnight as tasks store it: "1:05", with AM or PM kept separately.
    private static func storedTime(_ minutes: Int) -> String {
        let h = (minutes / 60) % 24
        return "\(h % 12 == 0 ? 12 : h % 12):\(String(format: "%02d", minutes % 60))"
    }

    // MARK: Starter categories
    /// As many as the free plan includes. People who already have GiGi keep the ones they have.
    static var starterCategories: [GCategory] { [
        GCategory(id:1,name:String(localized: "Work"),color:"#3D5AFE"),
        GCategory(id:4,name:String(localized: "Meetings"),color:"#FF6B9D"),
        GCategory(id:5,name:String(localized: "Client"),color:"#9C27B0"),
    ] }
}
