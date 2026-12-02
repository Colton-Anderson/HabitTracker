//
//  Habit.swift
//  HabitTracker
//

import Foundation
import SwiftData

@Model
final class Habit {
    var name: String
    var icon: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog] = []

    init(name: String, icon: String = "checkmark.circle") {
        self.name = name
        self.icon = icon
        self.createdAt = .now
    }

    /// True if there's a log entry for the given day.
    func isDone(on day: Date = .now) -> Bool {
        logs.contains { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    /// Consecutive days completed, counting back from today
    /// (or from yesterday, if today isn't done yet).
    var currentStreak: Int {
        let cal = Calendar.current
        let doneDays = Set(logs.map { cal.startOfDay(for: $0.date) })
        var day = cal.startOfDay(for: .now)
        if !doneDays.contains(day) {
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        var streak = 0
        while doneDays.contains(day) {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return streak
    }
}

/// One row per completion. Storing completions (rather than a "done" flag)
/// gives history for streaks, calendars, and charts later.
@Model
final class HabitLog {
    var date: Date
    var habit: Habit?

    init(date: Date = .now) {
        self.date = date
    }
}
