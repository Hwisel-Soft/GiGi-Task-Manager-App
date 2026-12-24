import SwiftUI

/// A page opened from Settings, with the system back button and title.
struct SettingsPage<Content: View>: View {
    @Environment(AppStore.self) var store
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) { content }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 40)
        }
        .background(store.C.bg)
        .navigationTitle(title)
        .inlineNavigationTitle()
    }
}

/// A rounded card of rows, with an optional heading above and note below.
struct SettingsGroup<Content: View>: View {
    @Environment(AppStore.self) var store
    let title: LocalizedStringKey?
    let footer: LocalizedStringKey?
    let content: Content

    init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .textCase(.uppercase)
                    .font(.footnote)
                    .foregroundColor(store.C.muted)
                    .padding(.horizontal, 16)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16)
                .background(store.C.card)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundColor(store.C.muted)
                    .padding(.horizontal, 16)
            }
        }
    }
}

/// Icon, name, optional value and an arrow. Wrap it in a NavigationLink or Button.
struct SettingsRow: View {
    @Environment(AppStore.self) var store
    let label: LocalizedStringKey
    let icon: String
    var value: String?
    var showsPro: Bool
    var opensOutside: Bool

    init(_ label: LocalizedStringKey, icon: String, value: String? = nil,
         showsPro: Bool = false, opensOutside: Bool = false) {
        self.label = label
        self.icon = icon
        self.value = value
        self.showsPro = showsPro
        self.opensOutside = opensOutside
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .foregroundColor(store.C.text)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(label).foregroundColor(store.C.text)
            Spacer(minLength: 8)
            if showsPro { ProBadge() }
            if let value { Text(value).foregroundColor(store.C.muted) }
            SettingsChevron(opensOutside: opensOutside)
        }
        .settingsRow()
    }
}

/// A name on the left and a picker or value on the right.
struct SettingsField<Control: View>: View {
    @Environment(AppStore.self) var store
    let label: LocalizedStringKey
    let control: Control

    init(_ label: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.label = label
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(label).foregroundColor(store.C.text)
            Spacer(minLength: 8)
            control
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(store.C.primary)
                .accessibilityLabel(Text(label))
        }
        .settingsRow()
    }
}

/// A switch. With `needsPro`, free users see it locked and tapping opens the upgrade screen.
struct SettingsToggle: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore
    let label: LocalizedStringKey
    @Binding var isOn: Bool
    var needsPro: Bool

    init(_ label: LocalizedStringKey, isOn: Binding<Bool>, needsPro: Bool = false) {
        self.label = label
        self._isOn = isOn
        self.needsPro = needsPro
    }

    var body: some View {
        if needsPro && !subStore.isPro {
            Button { subStore.showPaywall = true } label: {
                HStack(spacing: 8) {
                    Text(label).foregroundColor(store.C.text)
                    ProBadge()
                    Spacer(minLength: 8)
                    SettingsChevron()
                }
                .settingsRow()
            }
            .buttonStyle(.plain)
        } else {
            HStack {
                Text(label).foregroundColor(store.C.text)
                Spacer(minLength: 8)
                Toggle(label, isOn: $isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(store.C.primary)
            }
            .settingsRow()
        }
    }
}

struct SettingsChevron: View {
    @Environment(AppStore.self) var store
    var opensOutside = false

    var body: some View {
        Image(systemName: opensOutside ? "arrow.up.right" : "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundColor(store.C.muted)
            .accessibilityHidden(true)
    }
}

struct SettingsDivider: View {
    @Environment(AppStore.self) var store
    var body: some View {
        Rectangle().fill(store.C.border).frame(height: 1)
    }
}

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                LinearGradient(colors: [Color(hex: "#1547CC"), Color(hex: "#6B3FD4")],
                               startPoint: .leading, endPoint: .trailing)
            )
            .clipShape(Capsule())
    }
}

extension View {
    /// Shared row size, so every line in Settings has the same height and tap area.
    func settingsRow() -> some View {
        self
            .font(.body)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .contentShape(Rectangle())
    }
}
