import SwiftUI

/// Short overview page. Each row opens a page that holds the actual controls.
struct SettingsView: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore
    private var C: GColors { store.C }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text("Settings")
                    .font(.title.weight(.heavy))
                    .foregroundColor(C.text)
                    .tracking(-1)
                    .padding(.top, 18)

                proStatusCard

                SettingsGroup("Planning") {
                    NavigationLink { TaskDefaultsPage() } label: {
                        SettingsRow("Task Defaults", icon: "slider.horizontal.3")
                    }
                    SettingsDivider()
                    NavigationLink { CategoriesPage() } label: {
                        SettingsRow("Categories", icon: "tag", value: "\(store.categories.count)")
                    }
                    SettingsDivider()
                    NavigationLink { CalendarSyncPage() } label: {
                        SettingsRow("Calendar Sync", icon: "calendar",
                                    value: store.calSync ? String(localized: "On") : String(localized: "Off"))
                    }
                }

                SettingsGroup("App") {
                    NavigationLink { NotificationsPage() } label: {
                        SettingsRow("Notifications", icon: "bell")
                    }
                    SettingsDivider()
                    NavigationLink { SiriPage() } label: {
                        SettingsRow("Siri", icon: "mic", showsPro: !subStore.isPro)
                    }
                    SettingsDivider()
                    NavigationLink { AppearancePage() } label: {
                        SettingsRow("Appearance", icon: "circle.lefthalf.filled")
                    }
                }

                SettingsGroup("Help & Legal") {
                    Button { store.showWelcome = true } label: {
                        SettingsRow("Getting Started", icon: "sparkles")
                    }
                    SettingsDivider()
                    Button { openBugReport() } label: {
                        SettingsRow("Report a Bug", icon: "ladybug", opensOutside: true)
                    }
                    SettingsDivider()
                    Button { gigiOpenURL(GiGiLinks.privacy) } label: {
                        SettingsRow("Privacy Policy", icon: "lock.shield", opensOutside: true)
                    }
                    SettingsDivider()
                    Button { gigiOpenURL(GiGiLinks.terms) } label: {
                        SettingsRow("Terms of Service", icon: "doc.text", opensOutside: true)
                    }
                }

                HStack(spacing: 4) {
                    Text("Version")
                    Text(appVersionString)
                }
                .font(.footnote)
                .foregroundColor(C.muted)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .background(C.bg)
        .hideNavigationBar()
    }

    var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    func openBugReport() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        #if os(iOS)
        let device = UIDevice.current.model
        let os = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #else
        let device = "Mac"
        let os = "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        #endif

        let body = """
**Build:** \(version) (\(build))
**Device:** \(device) · \(os)

**Steps to reproduce:**
1.

**Expected behavior:**


**Actual behavior:**


"""
        var comps = URLComponents(string: "mailto:info@hwisel.com")!
        comps.queryItems = [
            URLQueryItem(name: "subject", value: "GiGi Bug Report — v\(version) (\(build))"),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = comps.url else { return }
        gigiOpenURL(url)
    }

    var proStatusCard: some View {
        Button {
            if !subStore.isPro { subStore.showPaywall = true }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: "#1547CC"), Color(hex: "#6B3FD4")],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 44, height: 44)
                    Image(systemName: "star.fill")
                        .font(.callout)
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(subStore.isPro ? "GiGi Pro" : "Upgrade to GiGi Pro")
                        .font(.body.weight(.semibold))
                        .foregroundColor(C.text)
                    Text(subStore.isPro
                         ? "All features unlocked"
                         : "Unlock Waiting, History, Siri & more")
                        .font(.caption)
                        .foregroundColor(C.muted)
                }
                Spacer()
                if subStore.isPro {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(C.muted)
                }
            }
            .padding(16)
            .background(C.card)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!subStore.isPro) // Not .disabled, which fades the card.
    }
}
