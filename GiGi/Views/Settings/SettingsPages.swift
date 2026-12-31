import SwiftUI

// The pages opened from SettingsView. Each page saves the settings it edits.

struct TaskDefaultsPage: View {
    @Environment(AppStore.self) var store

    var body: some View {
        @Bindable var store = store
        SettingsPage("Task Defaults") {
            SettingsGroup {
                SettingsField("Default Duration") {
                    Picker("", selection: $store.defaultDuration) {
                        ForEach(AppStore.durations, id: \.self) { Text(AppStore.durationLabel($0)).tag($0) }
                    }
                }
                SettingsDivider()
                SettingsField("Default Priority") {
                    Picker("", selection: $store.defaultPriority) {
                        ForEach(Priority.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                SettingsDivider()
                SettingsField("Default Category") {
                    Picker("", selection: $store.defaultCategory) {
                        Text("None").tag("")
                        ForEach(store.categories) { Text($0.name).tag($0.name) }
                    }
                }
                SettingsDivider()
                SettingsField("Default Sort") {
                    Picker("", selection: $store.defaultTaskSort) {
                        ForEach(TaskSort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
            }
        }
        .onChange(of: store.defaultDuration) { _, _ in store.save() }
        .onChange(of: store.defaultPriority) { _, _ in store.save() }
        .onChange(of: store.defaultTaskSort) { _, _ in store.save() }
        .onChange(of: store.defaultCategory) { _, _ in store.save() }
    }
}

struct CategoriesPage: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    var body: some View {
        SettingsPage("Categories") {
            SettingsGroup {
                ForEach(store.categories) { cat in
                    Button {
                        store.editingCategoryId = cat.id
                        store.catForm = CatForm(name: cat.name, color: cat.color)
                        store.showCategorySheet = true
                    } label: {
                        HStack(spacing: 14) {
                            Circle()
                                .fill(Color(hex: cat.color))
                                .frame(width: 14, height: 14)
                                .frame(width: 26)
                            Text(cat.name).foregroundColor(C.text)
                            Spacer()
                            SettingsChevron()
                        }
                        .settingsRow()
                    }
                    .buttonStyle(.plain)
                    SettingsDivider()
                }
                Button {
                    store.editingCategoryId = nil
                    store.catForm = CatForm()
                    store.showCategorySheet = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "plus").frame(width: 26)
                        Text("Add Category")
                        Spacer()
                    }
                    .foregroundColor(C.primary)
                    .settingsRow()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct CalendarSyncPage: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    var body: some View {
        @Bindable var store = store
        SettingsPage("Calendar Sync") {
            SettingsGroup(footer: "Add booked tasks to your calendar") {
                SettingsToggle("Calendar Sync", isOn: $store.calSync)
                if store.calSync {
                    SettingsDivider()
                    SettingsField("GiGi Calendar") {
                        Text(store.gigiCalendarName).foregroundColor(C.muted)
                    }
                }
            }
            if store.calSync {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Conflict detection checks all calendars connected to iOS.")
                    Text("To include Outlook or work events, add your account in iOS Settings → Calendar.")
                }
                .font(.footnote)
                .foregroundColor(C.muted)
                .padding(.horizontal, 16)
            }
        }
        .onChange(of: store.calSync) { _, newVal in
            store.save()
            if newVal { store.requestCalendarAccessIfNeeded() }
        }
    }
}

struct NotificationsPage: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore
    @State private var notificationsOff = false
    private var C: GColors { store.C }

    var body: some View {
        @Bindable var store = store
        SettingsPage("Notifications") {
            if notificationsOff {
                SettingsGroup(footer: "GiGi can't remind you until you turn them on.") {
                    Button { gigiOpenNotificationSettings() } label: {
                        SettingsRow("Notifications are off", icon: "bell.slash", opensOutside: true)
                    }
                    .buttonStyle(.plain)
                }
            }

            SettingsGroup(footer: "Prompt when a booked task's time passes") {
                SettingsToggle("Lapsed Session Alert", isOn: $store.lapsedAlert)
            }

            SettingsGroup(footer: "A digest of your day, every morning") {
                SettingsToggle("Morning Summary", isOn: $store.morningSummary, needsPro: true)
                if subStore.isPro && store.morningSummary {
                    SettingsDivider()
                    SettingsField("Summary time") {
                        DatePicker("", selection: morningTimeBinding, displayedComponents: .hourAndMinute)
                    }
                    notificationPreview.padding(.bottom, 14)
                }
            }

            SettingsGroup(footer: "Your accomplishments, once a week") {
                SettingsToggle("Weekly Stats", isOn: $store.weeklyStats, needsPro: true)
                if subStore.isPro && store.weeklyStats {
                    SettingsDivider()
                    SettingsField("Day") {
                        Picker("", selection: $store.weeklyDay) {
                            ForEach(1...7, id: \.self) { Text(AppStore.weekdayNames[$0 - 1]).tag($0) }
                        }
                    }
                    SettingsDivider()
                    SettingsField("Time") {
                        DatePicker("", selection: weeklyTimeBinding, displayedComponents: .hourAndMinute)
                    }
                }
            }
        }
        .task { notificationsOff = await store.notificationsAreOff() }
        .onChange(of: store.lapsedAlert) { _, on in saveSwitch(on) }
        .onChange(of: store.morningSummary) { _, on in saveSwitch(on) }
        .onChange(of: store.weeklyStats) { _, on in saveSwitch(on) }
        .onChange(of: [store.morningHour, store.morningMinute, store.weeklyDay, store.weeklyHour, store.weeklyMinute]) { _, _ in
            store.save()
        }
    }

    private func saveSwitch(_ on: Bool) {
        store.save()
        if on { Task { notificationsOff = await !store.requestNotifications() } }
    }

    var weeklyTimeBinding: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = store.weeklyHour
                c.minute = store.weeklyMinute
                return Calendar.current.date(from: c) ?? Env.now
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                store.weeklyHour = c.hour ?? 18
                store.weeklyMinute = c.minute ?? 0
            }
        )
    }

    var morningTimeBinding: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = store.morningHour
                c.minute = store.morningMinute
                return Calendar.current.date(from: c) ?? Env.now
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                store.morningHour = c.hour ?? 8
                store.morningMinute = c.minute ?? 0
            }
        )
    }

    var notificationPreview: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(LinearGradient(colors: [C.primary, C.pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 36, height: 36)
                        Text("G")
                            .font(.callout.weight(.heavy))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack {
                            Text("GiGi").font(.caption.bold()).foregroundColor(C.text)
                            Spacer()
                            Text(store.morningTimeLabel).font(.caption2).foregroundColor(C.muted)
                        }
                        Text(store.nextMorningBody)
                            .font(.caption)
                            .foregroundColor(C.sub)
                    }
                }
                Text("This is how your morning notification will appear.")
                    .font(.caption2)
                    .foregroundColor(C.muted)
            }
            .padding(12)
            .background(C.bg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct SiriPage: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    // Keep in step with GiGiShortcuts.
    private let examples = [
        "add a task to GiGi",
        "schedule a task in GiGi",
        "complete a task in GiGi",
        "what's on GiGi today",
        "what's next in GiGi",
        "what's overdue in GiGi",
        "how am I doing in GiGi"
    ]

    var body: some View {
        SettingsPage("Siri") {
            SettingsGroup("Say to Siri") {
                ForEach(examples, id: \.self) { phrase in
                    Text("“Hey Siri, \(phrase)”")
                        .foregroundColor(C.text)
                        .settingsRow()
                    if phrase != examples.last { SettingsDivider() }
                }
            }
        }
    }
}

struct AppearancePage: View {
    @Environment(AppStore.self) var store

    var body: some View {
        @Bindable var store = store
        SettingsPage("Appearance") {
            SettingsGroup {
                SettingsToggle("Dark Mode", isOn: $store.darkMode)
            }
            SettingsGroup(footer: "Tinted backgrounds on calendar cards") {
                SettingsToggle("Colorful Task Cards", isOn: $store.colorfulCards)
            }
            #if os(iOS)
            SettingsGroup(footer: "Turn off to hide them on the Lock Screen") {
                SettingsToggle("Task Names in Widgets", isOn: $store.widgetShowsNames)
            }
            #endif
        }
        .onChange(of: store.darkMode) { _, _ in store.save() }
        .onChange(of: store.colorfulCards) { _, _ in store.save() }
        .onChange(of: store.widgetShowsNames) { _, _ in store.save() }
    }
}
