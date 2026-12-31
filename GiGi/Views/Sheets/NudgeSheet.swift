import SwiftUI

struct NudgeSheet: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    private var task: GTask? { store.selectedTask() }
    private var nudgeMessage: String {
        guard let t = task else { return "" }
        let notePart: String
        if let note = t.waitingNote, !note.isEmpty {
            let trimmed = note.trimmingCharacters(in: .whitespaces)
            let punctuated = trimmed.last.map { ".!?".contains($0) } == true ? trimmed : "\(trimmed)."
            notePart = " \(punctuated)"
        } else {
            notePart = ""
        }
        guard let name = t.waitingOn, !name.isEmpty else {
            return String(localized: "Hey there, just following up on \"\(t.title)\".\(notePart) Thanks!")
        }
        return String(localized: "Hey \(name), just following up on \"\(t.title)\".\(notePart) Thanks!")
    }

    /// .urlQueryAllowed leaves "&" and "#" alone, which cut the message short at that point.
    static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&#+=?"))) ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let t = task {
                    Text("Following up with \(t.waitingOn?.isEmpty == false ? t.waitingOn! : String(localized: "someone")) about:")
                        .font(.callout)
                        .foregroundColor(C.sub)

                    Text(t.title)
                        .font(.callout.bold())
                        .foregroundColor(C.text)

                    // Pre-filled message
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MESSAGE")
                            .font(.caption2.bold())
                            .foregroundColor(C.muted)
                            .tracking(0.8)
                        Text(nudgeMessage)
                            .font(.callout)
                            .foregroundColor(C.text)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(C.bg)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.border, lineWidth: 1.5))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Action buttons
                    VStack(spacing: 10) {
                        #if os(iOS)
                        nudgeButton(label: "Messages", icon: "message.fill", bg: C.green) {
                            let encoded = Self.encode(nudgeMessage)
                            if let url = URL(string: "sms:?body=\(encoded)") {
                                gigiOpenURL(url)
                            }
                            store.showNudgeSheet = false
                        }
                        #endif
                        nudgeButton(label: "Mail", icon: "envelope.fill", bg: C.primary) {
                            let subject = Self.encode(String(localized: "Following up: \(t.title)"))
                            let body = Self.encode(nudgeMessage)
                            if let url = URL(string: "mailto:?subject=\(subject)&body=\(body)") {
                                gigiOpenURL(url)
                            }
                            store.showNudgeSheet = false
                        }
                        nudgeButton(label: "Copy", icon: "doc.on.doc.fill", bg: C.card, fgColor: C.text, bordered: true) {
                            gigiCopyToClipboard(nudgeMessage)
                            store.showNudgeSheet = false
                        }
                    }
                }
            }
            .padding(24)
            }
            .background(C.bg)
            .navigationTitle("Nudge")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { store.showNudgeSheet = false }
                        .foregroundColor(C.primary)
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(C.bg)
        #endif
    }

    @ViewBuilder
    func nudgeButton(label: LocalizedStringKey, icon: String, bg: Color, fgColor: Color = .white, bordered: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.subheadline.bold())
                .foregroundColor(fgColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(bg)
                .overlay(bordered ? RoundedRectangle(cornerRadius: 16).stroke(C.border, lineWidth: 1.5) : nil)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
