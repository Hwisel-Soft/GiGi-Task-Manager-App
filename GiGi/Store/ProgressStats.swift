import Foundation

struct DayProgress {
    let done: Int
    let remaining: Int
    var total: Int { done + remaining }
    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    var isComplete: Bool { done > 0 && remaining == 0 }
}

struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let stars: Int
    let dayComplete: Bool
    let streak: Int
}

extension AppStore {
    private var todayKey: String { ISO8601DateFormatter.localDate().string(from: Env.now) }

    /// 1 star per task, +1 for high priority, +1 for a task that was carried over.
    func stars(for task: GTask) -> Int {
        1 + (task.priority == .high ? 1 : 0) + ((task.age > 0 || task.autoRolled == true) ? 1 : 0)
    }

    var totalStars: Int {
        completedTasks.reduce(0) { $0 + stars(for: $1) }
    }

    var dayProgress: DayProgress {
        let key = todayKey
        let done = completedTasks.filter { $0.completedDateLabel == key }.count
        var open = Set(todaysScheduledTasks.map(\.id))
        // A task carried forward to tomorrow is listed as lapsed but no longer counts against today.
        lapsedTasks.filter { ($0.bookedDate ?? key) <= key }.forEach { open.insert($0.id) }
        waitingTasks.filter { isFollowUpDue($0) }.forEach { open.insert($0.id) }
        return DayProgress(done: done, remaining: open.count)
    }

    /// Consecutive days with at least one completion. Today stays open until the day ends,
    /// and one missed day in any seven is forgiven (a rest day).
    var streakDays: Int { streakDays(asOf: Env.now) }

    func streakDays(asOf date: Date) -> Int {
        let fmt = ISO8601DateFormatter.localDate()
        let cal = Calendar.current
        let doneDays = Set(completedTasks.compactMap { $0.completedDateLabel })
        var day = cal.startOfDay(for: date)
        if !doneDays.contains(fmt.string(from: day)) {
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        var sinceRest = 7
        for _ in 0..<400 {
            if doneDays.contains(fmt.string(from: day)) {
                count += 1
                sinceRest = min(sinceRest + 1, 7)
            } else if sinceRest >= 7 {
                sinceRest = 0
            } else {
                break
            }
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    func celebrateCompletion(of task: GTask) {
        let progress = dayProgress
        let key = todayKey
        var dayComplete = false
        if progress.isComplete, progress.done >= 2,
           UserDefaults.standard.string(forKey: "gigi.lastDayComplete") != key {
            UserDefaults.standard.set(key, forKey: "gigi.lastDayComplete")
            dayComplete = true
        }
        celebration = Celebration(stars: stars(for: task), dayComplete: dayComplete, streak: streakDays)
        gigiHaptic(dayComplete ? .success : .light)
    }
}
