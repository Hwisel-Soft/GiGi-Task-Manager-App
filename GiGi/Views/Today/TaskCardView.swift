import SwiftUI

struct TaskCardView: View {
    let task: GTask
    var showStateBadge: Bool = false
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore

    @State private var offset: CGFloat = 0
    @State private var isOpen = false
    private let openWidth: CGFloat = 204

    private var C: GColors { store.C }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Action buttons behind card
            HStack(spacing: 0) {
                actionBtn(label: "Done", icon: "checkmark", bg: C.green) {
                    close(); store.completeTask(task.id)
                }
                actionBtn(label: "Waiting", icon: "hourglass", bg: C.purple) {
                    close()
                    if subStore.isPro {
                        store.selectedTaskId = task.id
                        store.showWaitingSheet = true
                    } else {
                        subStore.showPaywall = true
                    }
                }
                actionBtn(label: "Delete", icon: "trash", bg: C.high, cornerRight: 16) {
                    close(); store.deleteTask(task.id)
                }
            }
            .frame(width: openWidth)
            // Combined into the card, "Done" became what VoiceOver's double tap did. The named actions below cover these.
            .accessibilityHidden(true)

            // Card face
            cardFace
                .offset(x: offset)
                .animation(.interpolatingSpring(stiffness: 300, damping: 30), value: offset)
                .horizontalPan { x in
                    offset = max(-openWidth, min(0, (isOpen ? -openWidth : 0) + x))
                } onEnded: { x in
                    if x < -30 { open() } else { close() }
                }
                .onTapGesture {
                    if isOpen { close() } else { store.openTask(task.id) }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.07), radius: 5, x: 0, y: 2)
        .onChange(of: store.swipedTaskId) { _, newId in
            if newId != task.id && isOpen { close() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(cardAccessibilityLabel)
        .accessibilityHint("Double tap to open")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { store.openTask(task.id) }
        .accessibilityAction(named: "Mark Complete") {
            store.completeTask(task.id)
        }
        .accessibilityAction(named: "Mark as Waiting") {
            if subStore.isPro {
                store.selectedTaskId = task.id
                store.showWaitingSheet = true
            } else {
                subStore.showPaywall = true
            }
        }
        .accessibilityAction(named: "Delete") {
            store.deleteTask(task.id)
        }
    }

    var cardFace: some View {
        HStack(spacing: 11) {
            // Checkbox
            Circle()
                .strokeBorder(
                    task.priority == .high ? C.high : C.border,
                    lineWidth: 1.5
                )
                .frame(width: 20, height: 20)

            // Content
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(C.text)
                    .fixedSize(horizontal: false, vertical: true)

                // Meta row
                HStack(spacing: 5) {
                    if let range = store.timeRangeLabel(task, separator: "–") {
                        let dateLabel = task.bookedDate.map { scheduledDateLabel($0) } ?? ""
                        let timeLabel = dateLabel.isEmpty ? range : "\(dateLabel) · \(range)"
                        Text(timeLabel)
                            .foregroundColor(store.isLapsed(task) ? C.high : C.primary)
                            .fontWeight(.semibold)
                    }
                    if let days = task.carriedDays, days > 0 {
                        Text("·").foregroundColor(C.border)
                        Text("\(days)d").foregroundColor(C.med).bold()
                    }
                    if let dl = task.deadline, daysUntilDeadline(dl) <= 3 {
                        Text("·").foregroundColor(C.border)
                        if daysUntilDeadline(dl) < 0 {
                            Text("Was due \(scheduledDateLabel(dl))").foregroundColor(C.high).bold()
                        } else {
                            Text("Due \(formattedDeadline(dl))").foregroundColor(C.high).bold()
                        }
                    }
                    if !task.category.isEmpty {
                        Text("·").foregroundColor(C.border)
                        Text(task.category).foregroundColor(C.muted)
                    }
                }
                .font(.caption2)

                if showStateBadge {
                    stateBadgeView.padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Priority badge (always visible)
            priorityBadgeCompact
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(cardBackground)
        .background(C.card) // The tints are see-through in dark mode; keep the swipe buttons hidden.
        .overlay(alignment: .leading) {
            if task.priority == .high {
                Rectangle()
                    .fill(C.high)
                    .frame(width: 3)
            }
        }
    }

    private var cardBackground: Color {
        guard showStateBadge else { return C.card }
        if store.isLapsed(task) { return C.highLight }
        if task.state == .waiting && store.isFollowUpDue(task) { return C.medLight }
        return C.card
    }

    @ViewBuilder
    private var priorityPill: some View {
        let (label, fg, bg): (String, Color, Color) = {
            switch task.priority {
            case .high: return ("High", C.high, C.highLight)
            case .medium: return ("Med", C.med, C.medLight)
            case .low: return ("Low", C.green, C.greenLight)
            }
        }()
        Text(label)
            .font(.caption2.bold())
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var priorityBadgeCompact: some View {
        let (label, fg, bg): (String, Color, Color) = {
            switch task.priority {
            case .high:   return ("High", C.high, C.highLight)
            case .medium: return ("Med", C.primary, C.primaryLight)
            case .low:    return ("Low", C.muted, C.border)
            }
        }()
        Text(label)
            .font(.caption2.bold())
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var stateBadgeView: some View {
        let lapsed = store.isLapsed(task)
        let carried = task.autoRolled == true && !lapsed
        let followUpOverdue = task.state == .waiting && store.isFollowUpDue(task)
        let (label, fg, bg): (String, Color, Color) = {
            if lapsed { return ("Lapsed", C.high, C.highLight) }
            if followUpOverdue { return ("Follow up", C.med, C.medLight) }
            switch task.state {
            case .booked: return ("Booked", C.green, C.greenLight)
            case .unscheduled: return ("Unscheduled", C.primary, C.primaryLight)
            case .waiting: return ("Waiting", C.purple, C.purpleLight)
            default: return ("", C.muted, C.card)
            }
        }()
        if carried {
            CarriedBadge(C: C)
        } else if !label.isEmpty {
            Text(label)
                .font(.caption2.bold())
                .foregroundColor(fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    @ViewBuilder
    func actionBtn(label: String, icon: String? = nil, emoji: String? = nil, bg: Color, cornerRight: CGFloat = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.callout.weight(.medium)) }
                else if let emoji { Text(emoji).font(.callout) }
                Text(label).font(.caption.bold())
            }
            .foregroundColor(.white)
            .frame(width: 68)
            .frame(maxHeight: .infinity)
            .background(bg)
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: cornerRight, topTrailingRadius: cornerRight))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var cardAccessibilityLabel: String {
        var parts = [task.title, "\(task.priority.label) priority"]
        if let range = store.timeRangeLabel(task, separator: " to ") {
            parts.append("Scheduled \(range)")
        }
        if let days = task.carriedDays, days > 0 { parts.append("Carried \(days) day\(days == 1 ? "" : "s")") }
        if store.isLapsed(task) { parts.append("Lapsed") }
        else if task.autoRolled == true { parts.append(String(localized: "Carried over")) }
        if !task.category.isEmpty { parts.append(task.category) }
        return parts.joined(separator: ", ")
    }

    func open() {
        store.swipedTaskId = task.id
        withAnimation(.interpolatingSpring(stiffness: 300, damping: 30)) {
            offset = -openWidth; isOpen = true
        }
    }

    func close() {
        store.swipedTaskId = nil
        withAnimation(.interpolatingSpring(stiffness: 300, damping: 30)) {
            offset = 0; isOpen = false
        }
    }

    private static let isoFmt: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter.localDate()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        return f
    }()
    private static let dayOfWeekFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE"; return f }()
    private static let scheduleLabelFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE MMM d"; return f }()
    private static let sameYearFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM d"; return f }()
    private static let fullYearFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"; return f }()

    func formattedDeadline(_ dl: String) -> String {
        guard dl.contains("-"), let d = Self.isoFmt.date(from: dl) else { return dl }
        let days = daysUntilDeadline(dl)
        if days == 0 { return "today" }
        if days == 1 { return "tomorrow" }
        return Self.dayOfWeekFmt.string(from: d)
    }

    func shortCreatedDate(_ iso: String) -> String {
        guard let d = Self.isoFmt.date(from: iso) else { return "" }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Added today" }
        if cal.isDateInYesterday(d) { return "Added yesterday" }
        let fmt = cal.component(.year, from: d) == cal.component(.year, from: Env.now) ? Self.sameYearFmt : Self.fullYearFmt
        return "Added \(fmt.string(from: d))"
    }

    func scheduledDateLabel(_ iso: String) -> String {
        guard let d = Self.isoFmt.date(from: iso) else { return "" }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInTomorrow(d) { return "Tomorrow" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        return Self.scheduleLabelFmt.string(from: d)
    }

    func daysUntilDeadline(_ dl: String) -> Int {
        guard let d = Self.isoFmt.date(from: dl) else { return Int.max }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Env.now)
        let end = cal.startOfDay(for: d)
        return cal.dateComponents([.day], from: start, to: end).day ?? Int.max
    }
}

/// Marks a task that moved to a new day because its session ended unfinished.
struct CarriedBadge: View {
    let C: GColors

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "arrow.clockwise")
            Text("Carried over")
        }
        .font(.caption2.bold())
        .foregroundColor(C.med)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(C.medLight)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
