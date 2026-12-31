import SwiftUI

struct TaskDetailView: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) private var subStore
    @Environment(\.dismiss) private var dismiss
    private var C: GColors { store.C }

    @State private var showDeleteConfirm = false
    @State private var showExtendPicker = false
    @State private var extendDate: Date = Calendar.current.date(byAdding: .day, value: 3, to: Env.now) ?? Env.now

    private var task: GTask? { store.selectedTask() }

    var body: some View {
        Group {
            if let task {
                content(task)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .background(C.bg)
    }

    @ViewBuilder
    func content(_ task: GTask) -> some View {
        VStack(spacing: 0) {
            // Nav bar
            HStack {
                #if os(iOS) // The Mac has its own back button in the toolbar.
                Button {
                    store.goBack()
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.callout.weight(.semibold))
                        Text("Back")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(C.primary)
                    .padding(.vertical, 10)
                    .padding(.trailing, 16)
                    .contentShape(Rectangle())
                }
                #endif
                Spacer()
                stateBadge(task)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 14)
            .background(C.card)
            .overlay(Divider().foregroundColor(C.border), alignment: .bottom)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Title block
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(C.priorityColor(task.priority))
                            .frame(width: 4)
                        VStack(alignment: .leading, spacing: 4) {
                            TitleField(task: task)
                                .id(task.id)
                            .font(.title2.weight(.heavy))
                            .foregroundColor(C.text)
                            .tracking(-0.5)
                            .tint(C.primary)
                            HStack(spacing: 10) {
                                if let cd = task.createdDate {
                                    Text("Added \(formattedCreatedDate(cd))")
                                        .font(.caption)
                                        .foregroundColor(C.muted)
                                }
                                if let days = task.carriedDays, days > 0 {
                                    Text("· Carried \(days)d")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(C.med)
                                }
                            }
                        }
                        .padding(.leading, 14)
                    }
                    .padding(.top, 22)

                    Divider().background(C.border).padding(.vertical, 18)

                    // Priority
                    sectionLabel("Priority")
                    PriorityPickerView(
                        selected: Binding(
                            get: { task.priority },
                            set: { store.updatePriority(task.id, $0) }
                        ),
                        C: C
                    )
                    .padding(.bottom, 20)

                    // Booked block
                    if task.state == .booked, let range = store.timeRangeLabel(task) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("BOOKED")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundColor(C.green)
                                    .tracking(0.8)
                                if let bd = task.bookedDate {
                                    Text(bookedDateFull(bd))
                                        .font(.footnote.weight(.semibold))
                                        .foregroundColor(C.sub)
                                }
                                Text(range)
                                    .font(.subheadline.bold())
                                    .foregroundColor(C.text)
                                if let other = store.overlap(with: task) {
                                    Label("Overlaps with \(other.title)", systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(C.med)
                                }
                            }
                            Spacer()
                            if store.calSync && task.calendarEventId != nil {
                                HStack(spacing: 5) {
                                    Image(systemName: "calendar")
                                        .font(.caption)
                                    Text("Synced")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundColor(C.green)
                            }
                        }
                        .padding(16)
                        .background(C.greenLight)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.bottom, 18)
                    }

                    // Waiting block
                    if task.state == .waiting {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("WAITING ON")
                                .font(.caption2.weight(.heavy))
                                .foregroundColor(C.purple)
                                .tracking(0.8)
                            Text(task.waitingOn ?? String(localized: "Someone"))
                                .font(.headline.bold())
                                .foregroundColor(C.text)
                            if let note = task.waitingNote {
                                Text(note)
                                    .font(.footnote)
                                    .foregroundColor(C.sub)
                                    .lineSpacing(4)
                                    .padding(.top, 2)
                            }
                            HStack(spacing: 8) {
                                Button { store.showNudgeSheet = true } label: {
                                    Label("Nudge", systemImage: "envelope")
                                        .font(.footnote.bold())
                                        .foregroundColor(C.purple)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.purple, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Send a follow-up message")
                                Button { store.unblockTask(task.id) } label: {
                                    Label("Got It", systemImage: "checkmark")
                                        .font(.footnote.bold())
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(C.purple)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Mark as unblocked, move back to unscheduled")
                            }
                            .padding(.top, 14)

                            // Extend follow-up row
                            Divider().padding(.top, 10)
                            Button {
                                if !showExtendPicker {
                                    let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]; isoFmt.timeZone = .current
                                    let tomorrow = Calendar.current.date(byAdding: .day, value: 1,
                                        to: Calendar.current.startOfDay(for: Env.now)) ?? Env.now
                                    let stored = isoFmt.date(from: task.followUpDate ?? "") ??
                                        (Calendar.current.date(byAdding: .day, value: 3, to: Env.now) ?? Env.now)
                                    extendDate = stored > tomorrow ? stored : tomorrow
                                }
                                showExtendPicker.toggle()
                            } label: {
                                HStack {
                                    Image(systemName: "calendar.badge.clock")
                                        .font(.footnote)
                                    Text(followUpLabel(task))
                                        .font(.footnote.weight(.semibold))
                                    Spacer()
                                    Image(systemName: showExtendPicker ? "chevron.up" : "chevron.down")
                                        .font(.caption2)
                                }
                                .foregroundColor(C.purple)
                                .padding(.top, 10)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Change the follow-up reminder date")

                            if showExtendPicker {
                                let tomorrow = Calendar.current.date(byAdding: .day, value: 1,
                                    to: Calendar.current.startOfDay(for: Env.now)) ?? Env.now
                                VStack(spacing: 10) {
                                    DatePicker("", selection: $extendDate, in: tomorrow..., displayedComponents: .date)
                                        .datePickerStyle(.compact)
                                        .labelsHidden()
                                        .tint(C.purple)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button {
                                        store.extendFollowUp(task.id, to: extendDate)
                                        showExtendPicker = false
                                    } label: {
                                        Text("Set Follow-up Date")
                                            .font(.footnote.weight(.heavy))
                                            .foregroundColor(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(C.purple)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.top, 6)
                            }
                        }
                        .padding(16)
                        .background(C.purpleLight)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.bottom, 18)
                    }

                    if isOpen(task) {
                        sectionLabel("Duration")
                        DurationChips(selected: Binding(
                            get: { task.duration ?? "" },
                            set: { store.updateDuration(task.id, $0) }
                        ))
                        .padding(.bottom, 18)

                        sectionLabel("Category")
                        CategoryChips(selected: Binding(
                            get: { task.category },
                            set: { store.updateCategory(task.id, $0) }
                        ))
                        .padding(.bottom, 18)

                        sectionLabel("Deadline")
                        DeadlineField(deadline: Binding(
                            get: { task.deadline ?? "" },
                            set: { store.updateDeadline(task.id, $0) }
                        ))
                        .padding(.bottom, 18)
                    }

                    // Why (motivation)
                    sectionLabel("Why does this matter?")
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb")
                            .font(.callout)
                            .foregroundColor(task.motivation?.isEmpty == false ? C.primary : C.muted)
                            .padding(.top, 2)
                        TextField("e.g. Keeps the team unblocked…", text: Binding(
                            get: { task.motivation ?? "" },
                            set: { store.updateMotivation(task.id, $0) }
                        ), axis: .vertical)
                            .font(.callout)
                            .foregroundColor(C.text)
                            .tint(C.primary)
                            .lineLimit(2...)
                    }
                    .padding(12)
                    .background(C.card)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(
                        task.motivation?.isEmpty == false ? C.primary : C.border, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.bottom, 18)

                    // Notes
                    sectionLabel("Notes")
                    let notesBinding = Binding(
                        get: { task.notes },
                        set: { store.updateNotes(task.id, $0) }
                    )
                    HStack(alignment: .top, spacing: 8) {
                        TextField("Add notes…", text: notesBinding, axis: .vertical)
                            .font(.callout)
                            .foregroundColor(C.text)
                            .tint(C.primary)
                            .lineSpacing(4)
                            .lineLimit(3...)
                        DictationButton(text: notesBinding)
                    }
                    .padding(12)
                    .frame(minHeight: 60, alignment: .topLeading)
                    .background(C.card)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(C.border, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.bottom, 18)

                    // Category of a finished task
                    if !isOpen(task) && !task.category.isEmpty {
                        sectionLabel("Category")
                        Text(task.category)
                            .font(.footnote.bold())
                            .foregroundColor(C.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(C.primaryLight)
                            .clipShape(Capsule())
                            .padding(.bottom, 24)
                    }

                    // Action buttons
                    VStack(spacing: 10) {
                        if task.state == .completed || task.state == .deleted {
                            Button { store.restoreTask(task.id) } label: {
                                Label("Restore Task", systemImage: "arrow.uturn.left")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(C.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 18))
                                    .shadow(color: C.primary.opacity(0.3), radius: 10, x: 0, y: 6)
                            }
                            .buttonStyle(.plain)
                        }
                        if task.state != .completed && task.state != .deleted {
                            Button { store.completeTask(task.id) } label: {
                                Label("Mark Complete", systemImage: "checkmark")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(C.green)
                                    .clipShape(RoundedRectangle(cornerRadius: 18))
                                    .shadow(color: C.green.opacity(0.3), radius: 10, x: 0, y: 6)
                            }
                            .buttonStyle(.plain)
                        }
                        if task.state == .unscheduled {
                            Button { if let id = store.selectedTaskId { store.openBookTime(for: id) } } label: {
                                Label("Schedule", systemImage: "calendar")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(C.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 15)
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(C.primary, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        if task.state == .booked {
                            Button { if let id = store.selectedTaskId { store.openBookTime(for: id) } } label: {
                                Label("Reschedule", systemImage: "calendar.badge.clock")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(C.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 15)
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(C.primary, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        if task.state != .waiting && task.state != .completed && task.state != .deleted {
                            Button {
                                if subStore.isPro { store.showWaitingSheet = true } else { subStore.showPaywall = true }
                            } label: {
                                HStack(spacing: 8) {
                                    Label("Mark as Waiting", systemImage: "hourglass")
                                    if !subStore.isPro { ProBadge() }
                                }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(C.purple)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 15)
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(C.purple, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                        if task.state != .deleted {
                            Button { showDeleteConfirm = true } label: {
                                Text("Delete Task")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(C.high)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                            }
                            .buttonStyle(.plain)
                            .confirmationDialog("Delete this task?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { store.deleteTask(task.id) }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("The task will be moved to Deleted and can be restored from History.")
                            }
                        }
                    }
                    .padding(.bottom, 40)
                }
                .padding(.horizontal, 24)
            }
        }
        .background(C.bg)
    }

    private func isOpen(_ task: GTask) -> Bool { task.state != .completed && task.state != .deleted }

    private static let isoFmt: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter.localDate()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        return f
    }()
    private static let fullDateFmt: DateFormatter = { let f = DateFormatter(); f.dateStyle = .full; f.timeStyle = .none; return f }()
    private static let mediumDateFmt: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .none; return f }()

    func bookedDateFull(_ iso: String) -> String {
        guard let d = Self.isoFmt.date(from: iso) else { return iso }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return String(localized: "Today") }
        if cal.isDateInTomorrow(d) { return String(localized: "Tomorrow") }
        if cal.isDateInYesterday(d) { return String(localized: "Yesterday") }
        return Self.fullDateFmt.string(from: d)
    }

    func formattedCreatedDate(_ iso: String) -> String {
        guard let d = Self.isoFmt.date(from: iso) else { return iso }
        return Self.mediumDateFmt.string(from: d)
    }

    @ViewBuilder func stateBadge(_ task: GTask) -> some View {
        let (label, color): (LocalizedStringKey, Color) = {
            switch task.state {
            case .unscheduled: return ("Unscheduled", C.primary)
            case .booked: return ("Booked", C.green)
            case .waiting: return ("Waiting", C.purple)
            case .completed: return ("Completed", C.muted)
            case .deleted: return ("Deleted", C.high)
            }
        }()
        Text(label)
            .font(.caption.bold())
            .foregroundColor(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    @ViewBuilder func sectionLabel(_ s: LocalizedStringKey) -> some View {
        Text(s)
            .textCase(.uppercase)
            .font(.caption2.bold())
            .foregroundColor(C.muted)
            .tracking(0.8)
            .padding(.bottom, 8)
    }

    func followUpLabel(_ task: GTask) -> String {
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]; isoFmt.timeZone = .current
        guard let dateStr = task.followUpDate, let date = isoFmt.date(from: dateStr) else {
            return String(localized: "Set Follow-up Date")
        }
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        return String(localized: "Follow-up: \(df.string(from: date))")
    }
}

/// Holds what's typed. The stored title is trimmed and never empty, so binding to it directly
/// swallowed the space between words and wouldn't let the old title be cleared.
private struct TitleField: View {
    let task: GTask
    @Environment(AppStore.self) private var store
    @State private var text: String
    @FocusState private var focused: Bool

    init(task: GTask) {
        self.task = task
        _text = State(initialValue: task.title)
    }

    var body: some View {
        TextField("Task title", text: $text, axis: .vertical)
            .focused($focused)
            .onChange(of: text) { _, new in
                if new.contains("\n") { // Return finishes editing.
                    text = new.replacingOccurrences(of: "\n", with: "")
                    focused = false
                } else {
                    store.updateTitle(task.id, new)
                }
            }
            .onChange(of: focused) { _, editing in if !editing { text = task.title } }
            .onChange(of: task.title) { _, new in if !focused { text = new } } // renamed on another device
    }
}
