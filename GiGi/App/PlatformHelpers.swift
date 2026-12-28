import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension View {
    @ViewBuilder
    func hideNavigationBar() -> some View {
        #if os(iOS)
        self.navigationBarHidden(true)
        #else
        self
        #endif
    }

    /// Mac sheets open too small for these forms and hide their buttons. No effect on iPhone.
    @ViewBuilder
    func macSheet(height: CGFloat = 640) -> some View {
        #if os(macOS)
        self.textFieldStyle(.plain).frame(width: 520, height: height)
        #else
        self
        #endif
    }

    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

enum GiGiLinks {
    static let privacy = URL(string: "https://gigitasks.com/privacy")!
    static let terms = URL(string: "https://gigitasks.com/terms")!
}

func gigiOpenURL(_ url: URL) {
    #if canImport(UIKit)
    UIApplication.shared.open(url)
    #elseif canImport(AppKit)
    NSWorkspace.shared.open(url)
    #endif
}

func gigiCopyToClipboard(_ text: String) {
    #if canImport(UIKit)
    UIPasteboard.general.string = text
    #elseif canImport(AppKit)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}

extension ISO8601DateFormatter {
    /// Date-only ("2026-12-22") formatter in the device time zone. The plain initializer defaults to GMT,
    /// which makes "today" roll over to tomorrow in the evening for users west of Greenwich.
    static func localDate() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        return f
    }
}

enum GHaptic { case light, success }

func gigiHaptic(_ kind: GHaptic) {
    #if canImport(UIKit)
    switch kind {
    case .light: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    #elseif canImport(AppKit)
    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    #endif
}

/// Opens GiGi's notification settings, for someone who has turned notifications off.
@MainActor func gigiOpenNotificationSettings() {
    #if os(iOS)
    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { gigiOpenURL(url) }
    #else
    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { gigiOpenURL(url) }
    #endif
}
