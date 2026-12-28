import SwiftUI
import WidgetKit

struct GiGiWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var C: GColors { scheme == .dark ? .dark : .light }
    private var day: WidgetSnapshot.Day { entry.day }
    private var isDone: Bool { day.done > 0 && day.remaining == 0 }

    var body: some View {
        // Swap content instantly. A dimmed Lock Screen draws single frames minutes apart, so the default
        // fade between entries froze on its first frame and left the old task showing.
        content
            .transition(.identity)
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
            .containerBackground(for: .widget) {
                switch family {
                case .systemSmall, .systemMedium: C.card
                default: Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Lock Screen

    private var circular: some View {
        Gauge(value: day.fraction) {
            Text("GiGi")
        } currentValueLabel: {
            VStack(spacing: 0) {
                Image(systemName: "flame.fill").font(.system(size: 13, weight: .bold))
                Text("\(day.streak)").font(.system(size: 15, weight: .heavy, design: .rounded))
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenProgress)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let next = entry.next {
                Text(when(next)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).widgetAccentable()
                title(next).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
            } else {
                Text("GiGi").font(.caption.weight(.semibold)).widgetAccentable()
                Text("Nothing booked").font(.headline).lineLimit(1)
            }
            HStack(spacing: 8) {
                Label("\(day.done)/\(day.total)", systemImage: "checkmark.circle")
                Label("\(day.streak)", systemImage: "flame.fill")
            }
            .labelStyle(TightLabel())
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenProgress)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inline: some View {
        if let next = entry.next {
            Label {
                Text("\(when(next, short: true)) \(entry.snapshot.showNames ? next.session.title : String(localized: "Task"))")
            } icon: {
                Image(systemName: "checkmark.circle")
            }
            .privacySensitive()
        } else {
            Label("Nothing booked", systemImage: "checkmark.circle")
        }
    }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ring(size: 52)
                Spacer()
                streak
            }
            Spacer(minLength: 8)
            nextUp(lines: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(spacing: 18) {
            VStack(spacing: 10) {
                ring(size: 68)
                streak
            }
            VStack(alignment: .leading, spacing: 9) {
                let items = Array(entry.items.prefix(3))
                if items.isEmpty {
                    nextUp(lines: 2)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, s in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(when(s)).font(.caption2.weight(.bold)).foregroundStyle(tint(s)).lineLimit(1)
                            title(s).font(.footnote.weight(.semibold)).foregroundStyle(C.text).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func nextUp(lines: Int) -> some View {
        if let next = entry.next {
            Text(when(next)).font(.caption.weight(.bold)).foregroundStyle(tint(next)).lineLimit(1).minimumScaleFactor(0.75)
            title(next).font(.subheadline.weight(.semibold)).foregroundStyle(C.text).lineLimit(lines)
        } else {
            Text(isDone ? "Day complete" : "Nothing booked")
                .font(.subheadline.weight(.bold)).foregroundStyle(C.text)
            Text(day.remaining > 0 ? "Still open: \(day.remaining)" : "Tap to plan something.")
                .font(.caption).foregroundStyle(C.muted)
        }
    }

    private func ring(size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(C.border, lineWidth: size * 0.13)
            Circle()
                .trim(from: 0, to: day.fraction)
                .stroke(isDone ? C.green : C.primary, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            if isDone {
                Image(systemName: "checkmark").font(.system(size: size * 0.32, weight: .heavy)).foregroundStyle(C.green)
            } else {
                Text("\(day.done)/\(day.total)")
                    .font(.system(size: size * 0.27, weight: .bold, design: .rounded))
                    .foregroundStyle(C.text)
                    .minimumScaleFactor(0.6)
                    .padding(size * 0.14)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenProgress)
    }

    private var streak: some View {
        HStack(spacing: 3) {
            // The drawn flame relies on its colours, which tinted Home Screens remove.
            if renderingMode == .fullColor {
                FlameIcon(size: 20, lit: day.streak > 0)
            } else {
                Image(systemName: "flame.fill").font(.footnote)
            }
            Text("\(day.streak)")
                .font(.system(.subheadline, design: .rounded).weight(.heavy))
                .foregroundStyle(day.streak > 0 ? Color(hex: "#F97316") : C.muted)
        }
        .accessibilityHidden(true)
    }

    // MARK: Text

    private func title(_ item: WidgetSnapshot.Item) -> some View {
        Text(entry.snapshot.showNames ? item.session.title : String(localized: "Booked task")).privacySensitive()
    }

    private func tint(_ item: WidgetSnapshot.Item) -> Color { item.isLapsed ? C.high : C.primary }

    /// "3:30 – 4:00 PM", "Lapsed · 3:30 PM", "Tomorrow 9:00 AM" or "Fri 9:00 AM".
    /// Never "Now": iOS can be several minutes late redrawing a dimmed Lock Screen, but a time range stays true.
    private func when(_ item: WidgetSnapshot.Item, short: Bool = false) -> String {
        let s = item.session
        let time = ClockTime.label(s.start)
        if item.isLapsed { return "\(String(localized: "Lapsed")) · \(time)" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: entry.date), to: cal.startOfDay(for: s.start)).day ?? 0
        switch days {
        case ...0: return short ? time : ClockTime.range(s.start, s.end)
        case 1: return String(localized: "Tomorrow \(time)")
        case 2...6: return "\(s.start.formatted(.dateTime.weekday(.abbreviated))) \(time)"
        default: return "\(s.start.formatted(.dateTime.month(.abbreviated).day())) \(time)"
        }
    }

    private var spokenProgress: Text {
        Text("Done today: \(day.done). Left today: \(day.remaining). Streak in days: \(day.streak).")
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}
