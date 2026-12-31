import SwiftUI
import StoreKit

/// When to ask for an App Store rating: only people who really use GiGi, right after they finish a task, and rarely.
/// Apple decides whether its prompt actually appears (at most three times a year, and never in TestFlight).
enum RatingPrompt {
    static let minTasks = 10
    static let minDays = 3
    static let gapDays = 120

    static var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    static func isDue(completed: [GTask], version: String = appVersion) -> Bool {
        guard completed.count >= minTasks,
              Set(completed.compactMap(\.completedDateLabel)).count >= minDays,
              Env.defaults.string(forKey: "gigi.ratingAskedVersion") != version else { return false }
        guard let last = Env.defaults.object(forKey: "gigi.ratingAskedAt") as? Double else { return true }
        return Env.now.timeIntervalSince1970 - last >= Double(gapDays) * 86_400
    }

    static func markAsked(version: String = appVersion) {
        Env.defaults.set(Env.now.timeIntervalSince1970, forKey: "gigi.ratingAskedAt")
        Env.defaults.set(version, forKey: "gigi.ratingAskedVersion")
    }
}

/// Asks once the "well done" animation has finished, if nothing else is on screen.
struct RatingPromptModifier: ViewModifier {
    @Environment(AppStore.self) private var store
    @Environment(SubscriptionStore.self) private var subStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: store.celebration) { old, new in
            guard old != nil, new == nil, RatingPrompt.isDue(completed: store.completedTasks) else { return }
            Task {
                try? await Task.sleep(for: .seconds(0.8))
                guard scenePhase == .active, store.celebration == nil, !store.isShowingSomething, !subStore.showPaywall,
                      RatingPrompt.isDue(completed: store.completedTasks) else { return }
                RatingPrompt.markAsked()
                requestReview()
            }
        }
    }
}

extension AppStore {
    /// A form, popup or task page is open, so this isn't the moment to interrupt.
    var isShowingSomething: Bool {
        showWelcome || showAddTask || showBookTime || showWaitingSheet || showNudgeSheet || showCategorySheet
            || showSiriInfo || showMicInfo || showDetail || lapsedTask != nil
    }
}
