import SwiftUI

// Fields shared by the New Task form and the task page.

struct DurationChips: View {
    @Environment(AppStore.self) private var store
    @Binding var selected: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AppStore.durations, id: \.self) { d in
                    let on = selected == d
                    Chip(isOn: on) { selected = d } label: {
                        Text(AppStore.durationLabel(d))
                            .font(.callout.weight(.semibold))
                            .foregroundColor(on ? store.C.primary : store.C.text)
                    }
                }
            }
        }
    }
}

struct CategoryChips: View {
    @Environment(AppStore.self) private var store
    @Binding var selected: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(isOn: selected.isEmpty) { selected = "" } label: {
                    Text("None")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(selected.isEmpty ? store.C.primary : store.C.muted)
                }
                .accessibilityLabel("No category")

                ForEach(names, id: \.self) { name in
                    let on = selected == name
                    Chip(isOn: on) { selected = name } label: {
                        HStack(spacing: 6) {
                            Circle().fill(store.categoryColor(name)).frame(width: 8, height: 8)
                            Text(name)
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(on ? store.C.primary : store.C.text)
                        }
                    }
                }
            }
        }
    }

    /// Includes the task's own category if it has since left the list.
    private var names: [String] {
        var seen = Set<String>()
        return (store.categories.map(\.name) + (selected.isEmpty ? [] : [selected])).filter { seen.insert($0).inserted }
    }
}

private struct Chip<Label: View>: View {
    @Environment(AppStore.self) private var store
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        let C = store.C
        Button(action: action) {
            label
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isOn ? C.primaryLight : C.card)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(isOn ? C.primary : C.border, lineWidth: 1.5))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// `deadline` is a date such as "2026-12-31", or empty for none.
struct DeadlineField: View {
    @Environment(AppStore.self) private var store
    @Binding var deadline: String

    var body: some View {
        let C = store.C
        if deadline.isEmpty {
            Button { deadline = Self.format.string(from: Env.now) } label: {
                HStack {
                    Image(systemName: "plus.circle").foregroundColor(C.primary)
                    Text("Add deadline")
                        .font(.callout)
                        .foregroundColor(C.primary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(C.card)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.border, lineWidth: 1.5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            HStack {
                // One that has passed still shows its own date, not today's.
                DatePicker("Deadline", selection: date, in: min(date.wrappedValue, Env.now)..., displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    .tint(C.primary)
                Spacer()
                Button { deadline = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(C.muted)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove deadline")
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(C.card)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.primary, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private static let format = ISO8601DateFormatter.localDate()

    private var date: Binding<Date> {
        Binding(get: { Self.format.date(from: deadline) ?? Env.now },
                set: { deadline = Self.format.string(from: $0) })
    }
}
