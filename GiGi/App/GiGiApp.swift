import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif

@main
struct GiGiApp: App {
    @State private var store: AppStore
    @State private var subStore: SubscriptionStore

    init() {
        #if DEBUG
        Env.prepareForUITests()
        #endif
        _store = State(initialValue: AppStore())
        _subStore = State(initialValue: SubscriptionStore())
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(store)
                .environment(subStore)
                .preferredColorScheme(store.darkMode ? .dark : .light)
                .dynamicTypeSize(.xSmall ... .xxLarge)
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) { await BackgroundRefresh.run() }
        #endif
        #if os(macOS)
        .defaultSize(width: 1000, height: 760)
        .commands {
            CommandGroup(replacing: .help) {
                Button("GiGi Help") {
                    NSWorkspace.shared.open(URL(string: "mailto:info@hwisel.com")!)
                }
            }
        }
        #endif
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if Env.isUnitTestHost { Color.clear } else { RootView() }
        #else
        RootView()
        #endif
    }
}

#if os(iOS)
/// iOS runs this now and then while GiGi is closed, so tasks changed on another device reach the widget.
enum BackgroundRefresh {
    static let id = "com.johnnassar.GiGi.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    @MainActor static func run() async {
        schedule()
        await AppStore.refreshInBackground()
    }
}
#endif

struct RootView: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var timerTick = 0

    // Re-evaluated every 60s via timerTick so the overlay fires while the app is open.
    // Without this, lapsedTask only refreshes on data changes, not on the clock.
    private var currentLapsedTask: GTask? {
        _ = timerTick
        return store.lapsedTask
    }

    var body: some View {
        @Bindable var store = store
        @Bindable var subStore = subStore
        ZStack(alignment: .bottom) {
            #if os(iOS)
            if store.showWelcome {
                WelcomeView().transition(.opacity)
            } else {
                MainTabView()
            }
            #else
            MainTabView()
            #endif
        }
        #if os(macOS)
        .sheet(isPresented: $store.showWelcome) { WelcomeView().interactiveDismissDisabled() }
        #endif
        .sheet(isPresented: $store.showAddTask) { AddTaskSheet().macSheet(height: 700) }
        .sheet(isPresented: $store.showBookTime) { BookTimeSheet().macSheet() }
        .sheet(isPresented: $store.showWaitingSheet) { WaitingSheet().macSheet(height: 560) }
        .sheet(isPresented: $store.showNudgeSheet) { NudgeSheet().macSheet(height: 460) }
        .sheet(isPresented: $store.showCategorySheet) { CategorySheet().macSheet(height: 560) }
        .sheet(isPresented: $store.showSiriInfo) { SiriInfoModal() }
        .sheet(isPresented: $store.showMicInfo) { MicInfoModal() }
        .sheet(isPresented: $subStore.showPaywall) { PaywallSheet().macSheet(height: 690) }
        .overlay {
            if let task = currentLapsedTask {
                LapsedSessionModal(task: task)
                    .id(task.id) // Or the reason typed for one task would carry over to the next.
                    .transition(.opacity)
                    .animation(.easeIn(duration: 0.2), value: true)
            }
        }
        .modifier(RatingPromptModifier())
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            timerTick += 1
            store.updateBadge()
            // Pull iCloud KV changes on every timer tick so cross-device sync
            // is never more than ~60s stale even when scenePhase doesn't fire.
            store.syncFromCloud()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { store.flushPendingSave() }
            #if os(iOS)
            if phase == .background {
                store.updateWidget(force: true)
                BackgroundRefresh.schedule()
            }
            #endif
            if phase == .active {
                store.syncFromCloud()
                store.save()
                timerTick += 1
                Task { await subStore.refreshStatus() } // It may have run out, or been bought on another device.
            }
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.syncFromCloud()
            store.save()
            timerTick += 1
        }
        #endif
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            store.syncFromCloud()
            store.save()
            timerTick += 1
        }
        #endif
        .onChange(of: subStore.isProStatusLoaded) { _, loaded in if loaded { store.setPro(subStore.isPro) } }
        .onChange(of: subStore.isPro) { _, pro in store.setPro(pro) }
        .task {
            GiGiShortcuts.updateAppShortcutParameters()
            // New users are asked from Getting Started, once they know what the reminders are for.
            if !store.showWelcome { await store.requestBadgePermissionIfNeeded() }
        }
    }
}
