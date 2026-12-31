#if os(macOS)
import SwiftUI

/// A month that fills the width it is given. Apple's graphical date picker has one small, fixed size on the Mac.
struct MonthCalendar: View {
    @Environment(AppStore.self) private var store
    @Binding var date: Date
    let minDate: Date
    @State private var month: Date

    private var cal: Calendar { Calendar.current }

    init(date: Binding<Date>, minDate: Date) {
        _date = date
        self.minDate = minDate
        _month = State(initialValue: Self.monthStart(date.wrappedValue))
    }

    static func monthStart(_ d: Date, _ cal: Calendar = .current) -> Date {
        cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    /// Six weeks, so the form doesn't change height from month to month.
    static func days(inMonth month: Date, _ cal: Calendar = .current) -> [Date] {
        let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        return (0..<42).compactMap { cal.date(byAdding: .day, value: $0 - lead, to: month) }
    }

    private var weekdays: [String] {
        let s = cal.shortStandaloneWeekdaySymbols, first = cal.firstWeekday - 1
        return Array(s[first...] + s[..<first])
    }

    private var canGoBack: Bool { month > Self.monthStart(minDate) }

    var body: some View {
        let C = store.C
        VStack(spacing: 6) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.title3.bold())
                    .foregroundColor(C.text)
                Spacer()
                arrow("chevron.left", "Previous month", by: -1).disabled(!canGoBack).opacity(canGoBack ? 1 : 0.3)
                arrow("chevron.right", "Next month", by: 1)
            }
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) {
                    Text($0).font(.caption.weight(.semibold)).foregroundColor(C.muted).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(Self.days(inMonth: month), id: \.self, content: cell)
            }
        }
        .padding(14)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .left: move(-1)
            case .right: move(1)
            case .up: move(-7)
            case .down: move(7)
            @unknown default: break
            }
        }
        .onChange(of: date) { _, new in month = Self.monthStart(new) }
    }

    private func arrow(_ icon: String, _ label: LocalizedStringKey, by n: Int) -> some View {
        Button { month = cal.date(byAdding: .month, value: n, to: month) ?? month } label: {
            Image(systemName: icon)
                .font(.callout.weight(.semibold))
                .foregroundColor(store.C.primary)
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func cell(_ day: Date) -> some View {
        let C = store.C
        if cal.isDate(day, equalTo: month, toGranularity: .month) {
            let on = cal.isDate(day, inSameDayAs: date), past = day < minDate
            Button { select(day) } label: {
                Text("\(cal.component(.day, from: day))")
                    .font(.title3.weight(on || cal.isDate(day, inSameDayAs: Env.now) ? .bold : .regular))
                    .foregroundColor(on ? .white : past ? C.muted.opacity(0.5) : cal.isDate(day, inSameDayAs: Env.now) ? C.primary : C.text)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(on ? C.primary : .clear))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(past)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            Color.clear.frame(height: 34).accessibilityHidden(true)
        }
    }

    private func move(_ days: Int) {
        if let d = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: date)), d >= minDate { select(d) }
    }

    /// Keeps the time of day, as the date picker did.
    private func select(_ day: Date) {
        let t = cal.dateComponents([.hour, .minute, .second], from: date)
        date = cal.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: t.second ?? 0, of: day) ?? day
    }
}
#endif
