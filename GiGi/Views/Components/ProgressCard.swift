import SwiftUI

struct ProgressCard: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    private let amber = Color(hex: "#F59E0B")
    private let flame = Color(hex: "#F97316")

    var body: some View {
        let p = store.dayProgress
        let streak = store.streakDays
        let stars = store.totalStars
        HStack(spacing: 14) {
            ring(p)
            VStack(alignment: .leading, spacing: 3) {
                Text(headline(p))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(C.text)
                Text(subline(p, streak))
                    .font(.caption)
                    .foregroundColor(C.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            HStack(spacing: 14) {
                VStack(spacing: 2) {
                    FlameIcon(size: 40, lit: streak > 0, animated: streak > 0)
                    Text("\(streak)")
                        .foregroundColor(streak > 0 ? flame : C.muted)
                }
                VStack(spacing: 2) {
                    StarIcon(size: 40)
                    Text("\(stars)")
                        .foregroundColor(amber)
                }
            }
            .font(.subheadline.weight(.heavy))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(headline(p)). \(subline(p, streak)). Streak in days: \(streak). Stars: \(stars).")
    }

    private func ring(_ p: DayProgress) -> some View {
        ZStack {
            Circle().stroke(C.border, lineWidth: 6)
            Circle()
                .trim(from: 0, to: p.fraction)
                .stroke(
                    p.isComplete ? C.green : C.primary,
                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: p.fraction)
            if p.isComplete {
                Image(systemName: "checkmark")
                    .font(.callout.weight(.heavy))
                    .foregroundColor(C.green)
            } else {
                Text("\(p.done)/\(p.total)")
                    .font(.caption.weight(.bold))
                    .foregroundColor(C.text)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: 46, height: 46)
    }

    private func headline(_ p: DayProgress) -> String {
        if p.total == 0 {
            return store.unscheduledTasks.isEmpty ? String(localized: "Clear day") : String(localized: "Nothing booked today")
        }
        if p.isComplete { return String(localized: "Day complete") }
        if p.done == 0 { return String(localized: "\(p.remaining) to do today") }
        return String(localized: "\(p.done) done, \(p.remaining) to go")
    }

    private func subline(_ p: DayProgress, _ streak: Int) -> String {
        if p.isComplete { return streak > 1 ? String(localized: "\(streak)-day streak. Well earned.") : String(localized: "Well earned.") }
        if p.total == 0 {
            let n = store.unscheduledTasks.count
            if n == 1 { return String(localized: "Book a time for your open task.") }
            return n == 0 ? String(localized: "Add something worth doing.") : String(localized: "Book time for one of your \(n) open tasks.")
        }
        if streak > 0 && p.done == 0 { return String(localized: "Finish one to keep your \(streak)-day streak.") }
        if streak > 0 { return String(localized: "\(streak)-day streak") }
        return String(localized: "Finish one to start a streak.")
    }
}
