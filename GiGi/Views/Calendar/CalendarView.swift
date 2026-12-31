import SwiftUI

struct CalendarView: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    /// Pages in the carousel: a year back, two years ahead.
    @State private var days = Array((CalDay.today - 365)...(CalDay.today + 730))

    private static let monthFmt: DateFormatter = .parts("MMMM yyyy")
    private static let rangeFmt: DateFormatter = .parts("MMM d")

    private var weekStart: Int { CalDay.startOfWeek(store.calDay) }

    private var weekRangeLabel: String {
        let f = Self.rangeFmt
        return "\(f.string(from: CalDay.date(weekStart))) – \(f.string(from: CalDay.date(weekStart + 6)))"
    }

    private func tasks(on day: Int) -> [GTask] {
        let iso = CalDay.iso(day)
        // A carried-forward task sits in its new slot like any other until that slot has passed.
        let carried = store.lapsedTasks.filter { !store.isLapsed($0) }
        return (store.scheduledTasks + carried).filter { t in
            if let bd = t.bookedDate { return bd == iso }
            return day == CalDay.today
        }
        .sorted { store.timeToMinutes($0.startTime, $0.period) < store.timeToMinutes($1.startTime, $1.period) }
    }

    private func completed(on day: Int) -> [GTask] {
        let iso = CalDay.iso(day)
        return store.completedTasks
            .filter { $0.completedDateLabel == iso }
            .sorted {
                if $0.startTime == nil { return false }
                if $1.startTime == nil { return true }
                return store.timeToMinutes($0.startTime, $0.period) < store.timeToMinutes($1.startTime, $1.period)
            }
    }

    private func lapsed(on day: Int) -> [GTask] {
        let iso = CalDay.iso(day)
        return store.lapsedTasks.filter { $0.bookedDate == iso && store.isLapsed($0) }
    }

    private func overdueWaiting(on day: Int) -> [GTask] {
        guard day == CalDay.today else { return [] }
        return store.waitingTasks.filter { store.isFollowUpDue($0) }
    }

    private func go(to day: Int) {
        let day = min(max(day, days.first!), days.last!)
        guard day != store.calDay else { return }
        // Slide to a neighbouring day; jump further than that, rather than scrolling through every page.
        if abs(day - store.calDay) == 1 {
            withAnimation(.easeInOut(duration: 0.25)) { store.calDay = day }
        } else {
            store.calDay = day
        }
    }

    private var weekSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { v in
                let w = v.translation.width
                guard abs(w) > 50, abs(w) > abs(v.translation.height) * 1.5 else { return }
                go(to: store.calDay + (w < 0 ? 7 : -7))
            }
    }

    #if os(macOS)
    // A mouse can't drag a ScrollView, so keep click-and-drag working on the Mac.
    private var mouseDaySwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { v in
                let w = v.translation.width
                guard abs(w) > 60, abs(w) > abs(v.translation.height) * 1.5 else { return }
                go(to: store.calDay + (w < 0 ? 1 : -1))
            }
    }
    #endif

    private var colorfulBgs: [Color] {
        [C.card, C.primaryLight, C.pinkLight, C.greenLight, C.medLight, C.purpleLight]
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(Self.monthFmt.string(from: CalDay.date(weekStart)))
                            .font(.footnote)
                            .foregroundColor(C.muted)
                        Spacer()
                        Button("Today") { go(to: CalDay.today) }
                            .buttonStyle(.plain)
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(C.primary)
                            .opacity(store.calDay == CalDay.today ? 0 : 1)
                            .disabled(store.calDay == CalDay.today)
                            .accessibilityHidden(store.calDay == CalDay.today)
                    }
                    HStack(spacing: 0) {
                        Button { go(to: store.calDay - 7) } label: {
                            Image(systemName: "chevron.left")
                                .font(.callout.weight(.semibold))
                                .foregroundColor(C.primary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Previous week")

                        Text(weekRangeLabel)
                            .font(.title.weight(.heavy))
                            .foregroundColor(C.text)
                            .tracking(-0.5)
                            .frame(maxWidth: .infinity)

                        Button { go(to: store.calDay + 7) } label: {
                            Image(systemName: "chevron.right")
                                .font(.callout.weight(.semibold))
                                .foregroundColor(C.primary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Next week")
                    }

                    // Week strip
                    HStack(spacing: 0) {
                        ForEach(weekStart..<(weekStart + 7), id: \.self) { day in
                            Button { go(to: day) } label: {
                                VStack(spacing: 4) {
                                    Text(String(Self.monthFmt.shortWeekdaySymbols[CalDay.weekday(day)].prefix(1)).uppercased())
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(.white.opacity(0.7))
                                    ZStack {
                                        if store.calDay == day {
                                            Circle().fill(Color.white).frame(width: 32, height: 32)
                                        }
                                        Text("\(Calendar.current.component(.day, from: CalDay.date(day)))")
                                            .font(.callout.bold())
                                            .foregroundColor(store.calDay == day ? C.primary : .white)
                                    }
                                    .frame(width: 32, height: 32)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle()) // Or only the digits themselves could be tapped.
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(CalDay.date(day).formatted(date: .complete, time: .omitted))
                            .accessibilityAddTraits(store.calDay == day ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(
                        LinearGradient(colors: [C.primary, Color(hex: "#5B73FF")],
                                       startPoint: .leading, endPoint: .trailing)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .padding(.top, 8)
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 16)
                .background(C.card)
                .highPriorityGesture(weekSwipe)

                // One page per day; the pages follow the finger and snap into place.
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(days, id: \.self) { day in
                            dayPage(day)
                                .containerRelativeFrame([.horizontal, .vertical])
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: Binding(get: { store.calDay }, set: { if let d = $0 { store.calDay = d } }))
                .scrollIndicators(.hidden)
                #if os(macOS)
                .simultaneousGesture(mouseDaySwipe)
                // Touching the sidebar, the scroll view runs underneath it and shifts every page by its width.
                .padding(.leading, 1)
                #endif
                .padding(.bottom, store.calDrawerOpen ? 352 : 92)
            }
            .background(C.bg)
            .hideNavigationBar()

            // Unscheduled Drawer
            UnscheduledDrawer()
                .padding(.bottom, 12)

            // FAB
            Button {
                store.openAddTask(on: CalDay.date(store.calDay))
            } label: {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [C.primary, C.primaryDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 58, height: 58)
                        .shadow(color: C.primary.opacity(0.4), radius: 12, x: 0, y: 6)
                    Text("+")
                        .font(.title.weight(.light))
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.bottom, store.calDrawerOpen ? 368 : 108)
            .padding(.trailing, 20)
            #if os(macOS)
            // In a short window the open drawer pushes it over the week strip. The toolbar has a + too.
            .opacity(store.calDrawerOpen ? 0 : 1)
            .allowsHitTesting(!store.calDrawerOpen)
            .accessibilityHidden(store.calDrawerOpen)
            #endif
        }
    }

    @ViewBuilder
    private func dayPage(_ day: Int) -> some View {
        let booked = tasks(on: day)
        let late = lapsed(on: day)
        let waiting = overdueWaiting(on: day)
        let done = completed(on: day)
        let count = booked.count + late.count + waiting.count + done.count
        VStack(spacing: 0) {
            Text(motivationalText(weekday: CalDay.weekday(day), count: count))
                .font(.footnote.weight(.semibold))
                .foregroundColor(C.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)

            ScrollView {
                if count == 0 {
                    VStack(spacing: 12) {
                        ArtBadge.forWeekday(CalDay.weekday(day))
                        Text(dayEmptyTitle(weekday: CalDay.weekday(day)))
                            .font(.headline.bold())
                            .foregroundColor(C.text)
                        Text("Tap + to schedule something.")
                            .font(.callout)
                            .foregroundColor(C.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(booked.enumerated()), id: \.element.id) { idx, task in
                            calTaskCard(task, bgIndex: idx % colorfulBgs.count)
                                .onTapGesture { store.openTask(task.id) }
                        }
                        ForEach(Array(late.enumerated()), id: \.element.id) { idx, task in
                            calTaskCard(task, bgIndex: idx % colorfulBgs.count, lapsed: true)
                                .onTapGesture { store.openTask(task.id) }
                        }
                        ForEach(Array(waiting.enumerated()), id: \.element.id) { idx, task in
                            calTaskCard(task, bgIndex: idx % colorfulBgs.count, waiting: true)
                                .onTapGesture { store.openTask(task.id) }
                        }
                        ForEach(Array(done.enumerated()), id: \.element.id) { idx, task in
                            calTaskCard(task, bgIndex: idx % colorfulBgs.count, completed: true)
                                .onTapGesture { store.openTask(task.id) }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                }
            }
        }
    }

    @ViewBuilder
    func calTaskCard(_ task: GTask, bgIndex: Int, completed: Bool = false, lapsed: Bool = false, waiting: Bool = false) -> some View {
        let bg = store.colorfulCards ? colorfulBgs[bgIndex] : C.card
        let isAutoRolled = task.autoRolled == true
        let iconName = completed ? "checkmark" : (lapsed ? "exclamationmark.circle" : (waiting ? "clock.badge.questionmark" : "clock"))
        let iconColor = completed ? C.green : (lapsed ? C.high : (waiting ? C.purple : C.priorityColor(task.priority)))
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(systemName: iconName)
                    .font(.body)
                    .foregroundColor(iconColor)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.bold())
                    .foregroundColor((completed || lapsed) ? C.muted : C.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .strikethrough(completed, color: C.muted)
                if let range = store.timeRangeLabel(task) {
                    Text(range)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(C.muted)
                }
                if waiting {
                    Text("Follow-up overdue · \(task.waitingOn ?? String(localized: "someone"))")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(C.purple)
                }
                if lapsed {
                    Text("Lapsed")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(C.high)
                }
                if isAutoRolled {
                    CarriedBadge(C: C)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(lapsed ? C.highLight : (waiting ? C.purpleLight : (completed ? C.card.opacity(0.5) : bg)))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            if lapsed {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(C.high.opacity(0.4), lineWidth: 1.5)
            } else if waiting {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(C.purple.opacity(0.4), lineWidth: 1.5)
            }
        }
        .opacity((completed || lapsed) ? 0.75 : 1.0)
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
    }

    func motivationalText(weekday day: Int, count: Int) -> LocalizedStringKey { // 0=Sun … 6=Sat
        let bucket = min(count, 3) // 0, 1, 2, 3+
        let table: [[LocalizedStringKey]] = [
            // Sun
            ["Rest up — the week starts fresh tomorrow.",
             "One task on Sunday? Respect.",
             "Getting ahead of the week.",
             "Productive Sunday incoming."],
            // Mon
            ["Clean slate to start the week.",
             "Kicking off Monday strong.",
             "Two tasks — solid Monday.",
             "Big Monday energy."],
            // Tue
            ["Tuesday: momentum day.",
             "One thing done is one thing won.",
             "Tuesday is underrated. Own it.",
             "Full Tuesday. Let's go."],
            // Wed
            ["Midweek check-in. You've got this.",
             "Halfway through. One task to show for it.",
             "Midweek and moving.",
             "Hump day, heavy load. You can do it."],
            // Thu
            ["Almost to the finish line.",
             "One more push before Friday.",
             "Strong finish to the week.",
             "Thursday sprint. Make it count."],
            // Fri
            ["Wrap it up and head into the weekend.",
             "One task to close out the week.",
             "Friday mode: focused.",
             "Crush Friday. Weekend earned."],
            // Sat
            ["Weekend — no pressure.",
             "Saturday task? You're dedicated.",
             "Weekend warrior.",
             "Full Saturday. Take breaks."],
        ]
        return table[day][bucket]
    }

    func dayEmptyTitle(weekday: Int) -> LocalizedStringKey {
        let titles: [LocalizedStringKey] = ["Clean slate!", "Wide open.", "Free as a bird.", "Nothing yet.", "All yours.", "Empty canvas.", "Open schedule."]
        return titles[weekday]
    }
}

// MARK: - Unscheduled Drawer

struct UnscheduledDrawer: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    var body: some View {
        VStack(spacing: 0) {
            // Handle
            HStack {
                Capsule()
                    .fill(C.border)
                    .frame(width: 36, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.spring()) { store.calDrawerOpen.toggle() } }

            if store.calDrawerOpen {
                // Header
                HStack {
                    Text("Unscheduled")
                        .font(.callout.weight(.heavy))
                        .foregroundColor(C.text)
                    ZStack {
                        Circle().fill(C.primary).frame(width: 22, height: 22)
                        Text("\(store.unscheduledTasks.count)")
                            .font(.caption2.bold())
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Button { withAnimation(.spring()) { store.calDrawerOpen = false } } label: {
                        Image(systemName: "chevron.down")
                            .font(.callout.weight(.semibold))
                            .foregroundColor(C.muted)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

                // Task rows
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(store.unscheduledTasks) { task in
                            HStack {
                                Circle()
                                    .fill(C.priorityColor(task.priority))
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(task.title)
                                        .font(.callout.weight(.semibold))
                                        .foregroundColor(C.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                    HStack(spacing: 6) {
                                        Text(task.priority.label)
                                            .font(.caption2)
                                            .foregroundColor(C.priorityColor(task.priority))
                                        if let days = task.carriedDays, days > 0 {
                                            Text("\(days)d")
                                                .font(.caption2)
                                                .foregroundColor(C.muted)
                                        }
                                    }
                                }
                                Spacer()
                                Button {
                                    store.openBookTime(for: task.id)
                                } label: {
                                    Text("Schedule")
                                        .font(.caption.weight(.heavy))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(C.primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                            .onTapGesture { store.openTask(task.id) }
                        }
                    }
                }
                .frame(maxHeight: 240)
            } else {
                // Collapsed strip
                HStack(spacing: 8) {
                    ZStack {
                        Circle().fill(C.primary).frame(width: 22, height: 22)
                        Text("\(store.unscheduledTasks.count)")
                            .font(.caption2.bold())
                            .foregroundColor(.white)
                    }
                    Text("Unscheduled · tap to schedule")
                        .font(.footnote.weight(.medium))
                        .foregroundColor(C.text)
                    Spacer()
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(C.muted)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.spring()) { store.calDrawerOpen = true } }
            }
        }
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: store.calDrawerOpen ? 20 : 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 20, x: 0, y: -8)
    }
}
