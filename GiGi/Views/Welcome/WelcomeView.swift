import SwiftUI

/// Getting Started: shown once on a new install, and again from Settings.
struct WelcomeView: View {
    @Environment(AppStore.self) var store
    @State private var page = 0
    @State private var firstTask = ""
    @FocusState private var typing: Bool

    private var C: GColors { store.C }
    private var taskTitle: String { firstTask.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                // The keyboard needs the room on small phones.
                if !typing { art.frame(height: page == 2 ? 190 : 270) }
                VStack(spacing: 12) {
                    Text(title)
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .foregroundColor(C.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(.body)
                        .foregroundColor(C.sub)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if page == 2 { taskField }
            }
            .padding(.horizontal, 28)
            .padding(.top, 72)
            .padding(.bottom, 24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .id(page)
            .transition(.opacity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { controls }
        .overlay(alignment: .topTrailing) { skipButton }
        .background(C.bg.ignoresSafeArea())
        #if os(macOS)
        .frame(width: 520, height: 640)
        #endif
    }

    // MARK: Text

    private var title: LocalizedStringKey {
        switch page {
        case 0: "Never lose a task"
        case 1: "Plan your day"
        default: "Add your first task"
        }
    }

    private var message: LocalizedStringKey {
        switch page {
        case 0: "Whatever you don't finish today moves to tomorrow, so nothing slips through."
        case 1: "Give a task a time and it lands on your calendar. GiGi can remind you when that time has passed and the task is still open."
        default: "What's one thing you need to get done? Type it or say it."
        }
    }

    // MARK: Controls

    /// Not on page 2: Apple asks for a single way forward on a page that leads to a permission request.
    @ViewBuilder
    private var skipButton: some View {
        if page != 1 {
            Button("Skip") { store.finishWelcome(firstTask: nil) }
                .font(.callout.weight(.semibold))
                .foregroundColor(C.muted)
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
        }
    }

    private var controls: some View {
        VStack(spacing: 18) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? C.primary : C.muted.opacity(0.35))
                        .frame(width: i == page ? 22 : 8, height: 8)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of 3")

            Button(action: advance) {
                Text(page == 2 ? "Add Task" : "Continue")
                    .font(.callout.weight(.heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(LinearGradient(colors: [Color(hex: "#1547CC"), Color(hex: "#0E32A0")],
                                               startPoint: .leading, endPoint: .trailing))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .disabled(page == 2 && taskTitle.isEmpty)
            .opacity(page == 2 && taskTitle.isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .background(C.bg)
    }

    private func advance() {
        switch page {
        case 0:
            withAnimation { page = 1 }
        case 1:
            Task {
                await store.requestBadgePermissionIfNeeded()
                withAnimation { page = 2 }
            }
        default:
            guard !taskTitle.isEmpty else { return }
            store.finishWelcome(firstTask: taskTitle)
        }
    }

    private var taskField: some View {
        HStack(spacing: 10) {
            TextField("Call the dentist", text: $firstTask)
                .font(.body)
                .foregroundColor(C.text)
                .tint(C.primary)
                .textFieldStyle(.plain)
                .focused($typing)
                .submitLabel(.done)
                .onSubmit(advance)
            DictationButton(text: $firstTask, label: "Dictate task title")
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(taskTitle.isEmpty ? C.border : C.primary, lineWidth: 2))
        .onTapGesture { typing = true }
    }

    // MARK: Pictures

    private var art: some View {
        Group {
            switch page {
            case 0: rolloverArt
            case 1: dayArt
            default: ArtBadge.done(size: 120)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var rolloverArt: some View {
        VStack(spacing: 14) {
            sampleCard("Call the dentist", detail: "Yesterday", color: C.muted).opacity(0.5).scaleEffect(0.92)
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 34)).foregroundStyle(.white, C.primary)
            sampleCard("Call the dentist", detail: "Today", color: C.primary)
        }
    }

    private var dayArt: some View {
        VStack(spacing: 12) {
            sampleSlot(9 * 60, "Send invoice", "#1547CC")
            sampleSlot(11 * 60 + 30, "Call the bank", "#2E7D32")
            sampleSlot(15 * 60, "Plan the week", "#9C27B0")
        }
    }

    private func sampleCard(_ title: LocalizedStringKey, detail: LocalizedStringKey, color: Color) -> some View {
        HStack(spacing: 14) {
            Circle().stroke(color, lineWidth: 2).frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(C.text)
                Text(detail).font(.caption.weight(.semibold)).foregroundColor(color)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }

    private func sampleSlot(_ minutes: Int, _ title: LocalizedStringKey, _ hex: String) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: ClockTime.label(minutes)).font(.footnote.weight(.bold)).monospacedDigit().foregroundColor(C.muted)
                .frame(width: 70, alignment: .trailing)
            HStack(spacing: 12) {
                Capsule().fill(Color(hex: hex)).frame(width: 4, height: 34)
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(C.text)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(C.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
        }
    }
}
