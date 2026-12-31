import SwiftUI
import EventKit

struct BookTimeSheet: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }
    private let durations = AppStore.durations

    private var taskTitle: String {
        store.selectedTask()?.title ?? String(localized: "Task")
    }

    private var conflict: GTask? {
        store.conflictingTask(
            hour: store.bookForm.hour,
            minute: store.bookForm.minute,
            period: store.bookForm.period,
            duration: store.bookForm.duration,
            excludeId: store.selectedTaskId
        )
    }

    private var externalConflict: EKEvent? { store.externalConflictingEvent }

    private var minDate: Date { Calendar.current.startOfDay(for: Env.now) }

    private var isTimeInPast: Bool {
        let cal = Calendar.current
        guard cal.isDateInToday(store.bookForm.date) else { return false }
        var h24 = store.bookForm.hour
        if store.bookForm.period == "PM" && h24 != 12 { h24 += 12 }
        if store.bookForm.period == "AM" && h24 == 12 { h24 = 0 }
        let start = cal.date(bySettingHour: h24, minute: store.bookForm.minute, second: 0,
                             of: store.bookForm.date) ?? store.bookForm.date
        return start < Env.now
    }

    private var bookLabel: LocalizedStringKey {
        if isTimeInPast { return "Choose a Future Time" }
        return conflict != nil || externalConflict != nil ? "Book It Anyway" : "Book It"
    }

    private func book() {
        if let id = store.selectedTaskId { store.bookTask(id) }
        else { store.showBookTime = false }
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Task name chip
                    HStack {
                        Text(taskTitle)
                            .font(.footnote.bold())
                            .foregroundColor(C.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(C.primaryLight)
                            .clipShape(Capsule())
                        Spacer()
                    }

                    // Date picker
                    #if os(macOS)
                    MonthCalendar(date: $store.bookForm.date, minDate: minDate)
                    #else
                    DatePicker("", selection: $store.bookForm.date,
                               in: minDate...,
                               displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(C.primary)
                        .labelsHidden()
                        .onChange(of: store.bookForm.date) { _, newVal in
                            if newVal < minDate { store.bookForm.date = minDate }
                        }
                    #endif

                    // Time picker (12-hour; AM/PM follows the hour)
                    sectionLabel("Time")
                    HStack(spacing: 6) {
                        #if os(iOS)
                        TimeWheel(form: $store.bookForm)
                            .frame(height: 150)
                            .clipped()
                        #else
                        // Menus instead of Picker on macOS — SwiftUI Picker drops
                        // tag 0 on macOS, showing the label instead of "00".
                        Menu(String(ClockTime.hour(store.bookForm.hour24))) {
                            ForEach(0..<24, id: \.self) { h in
                                Button("\(ClockTime.hour(h)) \(ClockTime.period(h * 60))") { store.bookForm.hour24 = h }
                            }
                        }
                        .frame(width: 80)
                        .accessibilityLabel("Hour")
                        .accessibilityValue("\(ClockTime.hour(store.bookForm.hour24)) \(ClockTime.period(store.bookForm.hour24 * 60))")

                        Text(":")
                            .font(.title.bold())
                            .foregroundColor(C.text)

                        Menu(String(format: "%02d", store.bookForm.minute)) {
                            ForEach([0, 15, 30, 45], id: \.self) { m in
                                Button(String(format: "%02d", m)) { store.bookForm.minute = m }
                            }
                        }
                        .frame(width: 80)
                        .accessibilityLabel("Minute")
                        .accessibilityValue("\(store.bookForm.minute)")

                        Text(ClockTime.period(store.bookForm.hour24 * 60))
                            .font(.headline)
                            .foregroundColor(C.text)
                        #endif
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(C.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Duration
                    sectionLabel("Duration")
                    HStack(spacing: 8) {
                        ForEach(durations, id: \.self) { d in
                            Button { store.bookForm.duration = d } label: {
                                Text(AppStore.durationLabel(d))
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(store.bookForm.duration == d ? C.primary : C.text)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(store.bookForm.duration == d ? C.primaryLight : C.card)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(store.bookForm.duration == d ? C.primary : C.border, lineWidth: 1.5)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Past time warning
                    if isTimeInPast {
                        HStack(spacing: 10) {
                            Image(systemName: "clock.badge.exclamationmark.fill")
                                .foregroundColor(C.high)
                            Text("This time has already passed. Please choose a future time.")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(C.text)
                        }
                        .padding(14)
                        .background(C.highLight)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // GiGi task conflict warning
                    if let c = conflict {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(C.med)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Conflicts with: \(c.title)")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(C.text)
                                if let range = store.timeRangeLabel(c) {
                                    Text("\(range)  ·  You can still proceed.")
                                        .font(.caption2)
                                        .foregroundColor(C.muted)
                                }
                            }
                        }
                        .padding(14)
                        .background(C.medLight)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // External calendar conflict warning
                    if let e = externalConflict {
                        HStack(spacing: 10) {
                            Image(systemName: "calendar.badge.exclamationmark")
                                .foregroundColor(C.high)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Calendar conflict: \(e.title ?? String(localized: "Event"))")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(C.text)
                                Text("\(externalConflictTimeLabel(e))  ·  You can still proceed.")
                                    .font(.caption2)
                                    .foregroundColor(C.muted)
                            }
                        }
                        .padding(14)
                        .background(C.highLight)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Book button. The Mac has it in the sheet's footer, next to Cancel.
                    #if os(iOS)
                    Button { book() } label: {
                        let blocked = isTimeInPast
                        Text(bookLabel)
                            .font(.callout.weight(.heavy))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                blocked
                                    ? LinearGradient(colors: [Color.gray, Color.gray.opacity(0.8)], startPoint: .leading, endPoint: .trailing)
                                    : LinearGradient(colors: [C.primary, C.primaryDark], startPoint: .leading, endPoint: .trailing)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: C.primary.opacity(blocked ? 0 : 0.35), radius: 10, x: 0, y: 6)
                    }
                    .buttonStyle(.plain)
                    .disabled(isTimeInPast)
                    #endif
                }
                .padding(24)
            }
            .background(C.bg)
            .navigationTitle("Book Time")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { store.showBookTime = false }
                        .foregroundColor(C.primary)
                }
                #if os(macOS)
                ToolbarItem(placement: .confirmationAction) {
                    Button(bookLabel) { book() }.disabled(isTimeInPast)
                }
                #endif
            }
        }
        #if os(iOS)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(C.bg)
        #endif
    }

    @ViewBuilder func sectionLabel(_ s: LocalizedStringKey) -> some View {
        Text(s)
            .textCase(.uppercase)
            .font(.caption2.bold())
            .foregroundColor(C.muted)
            .tracking(0.8)
    }

    func externalConflictTimeLabel(_ event: EKEvent) -> String {
        guard let start = event.startDate, let end = event.endDate else { return "" }
        return "\(ClockTime.label(start)) – \(ClockTime.label(end))"
    }
}
