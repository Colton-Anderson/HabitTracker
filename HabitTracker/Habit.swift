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
    /// First day the habit is tracked. Set to an earlier date to backfill;
    /// nil means it starts the day it was created. Optional so existing
    /// stores migrate without a default.
    var startDate: Date?

    // Cadence is stored as flat fields (each with a default) so SwiftData can
    // migrate existing stores. Read and write it through `cadence`.
    var cadenceKind: String = Cadence.Kind.daily.rawValue
    var cadenceWeekdays: [Int] = [2, 3, 4, 5, 6]
    var cadenceTimesPerWeek: Int = 3
    var cadenceInterval: Int = 2

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog] = []

    init(name: String, icon: String = "checkmark.circle", cadence: Cadence = .daily, startDate: Date? = nil) {
        self.name = name
        self.icon = icon
        self.createdAt = .now
        self.startDate = startDate.map { Calendar.current.startOfDay(for: $0) }
        self.cadence = cadence
    }

    var cadence: Cadence {
        get {
            switch Cadence.Kind(rawValue: cadenceKind) ?? .daily {
            case .daily: .daily
            case .weekdays: .weekdays(Set(cadenceWeekdays))
            case .weekly: .timesPerWeek(cadenceTimesPerWeek)
            case .interval: .everyNDays(cadenceInterval)
            }
        }
        set {
            cadenceKind = newValue.kind.rawValue
            switch newValue {
            case .daily: break
            case .weekdays(let days): cadenceWeekdays = days.sorted()
            case .timesPerWeek(let n): cadenceTimesPerWeek = n
            case .everyNDays(let n): cadenceInterval = n
            }
        }
    }

    // MARK: - Schedule

    private var cal: Calendar { .current }
    /// The first tracked day (start date if backfilled, otherwise creation day).
    var startDay: Date { cal.startOfDay(for: startDate ?? createdAt) }

    /// The check-in (yes or no) recorded for a day, if any.
    func log(on day: Date) -> HabitLog? {
        logs.first { cal.isDate($0.date, inSameDayAs: day) }
    }

    /// True if the habit was marked done on the given day.
    func isDone(on day: Date = .now) -> Bool {
        log(on: day)?.completed == true
    }

    /// Completions in the week containing `day`, optionally only those before `cutoff`.
    func completions(inWeekOf day: Date, before cutoff: Date? = nil) -> Int {
        guard let week = cal.dateInterval(of: .weekOfYear, for: day) else { return 0 }
        let end = cutoff.map { min(week.end, cal.startOfDay(for: $0)) } ?? week.end
        return logs.filter { $0.completed && $0.date >= week.start && $0.date < end }.count
    }

    /// Whether the habit counts toward the given day's score.
    func isDue(on day: Date) -> Bool {
        let d = cal.startOfDay(for: day)
        guard d >= startDay else { return false }
        switch cadence {
        case .daily:
            return true
        case .weekdays(let days):
            return days.contains(cal.component(.weekday, from: d))
        case .everyNDays(let n):
            let offset = cal.dateComponents([.day], from: startDay, to: d).day ?? 0
            return offset % max(n, 1) == 0
        case .timesPerWeek(let n):
            // Due until the weekly goal has been met earlier in the week.
            return completions(inWeekOf: d, before: d) < n
        }
    }

    /// Whether the habit should be listed in the check-in sheet for a day.
    func appears(on day: Date) -> Bool {
        guard cal.startOfDay(for: day) >= startDay else { return false }
        if case .timesPerWeek = cadence { return true } // extra sessions are always welcome
        return isDue(on: day) || log(on: day) != nil
    }

    // MARK: - Streaks

    var streakUnit: String {
        if case .timesPerWeek = cadence { return "wk" }
        return "d"
    }

    /// Consecutive scheduled occurrences completed, counting back from today.
    /// Weekly-goal habits count consecutive weeks where the goal was met.
    /// Today (or this week) doesn't break the streak while it's still in progress.
    var currentStreak: Int {
        let today = cal.startOfDay(for: .now)

        if case .timesPerWeek(let goal) = cadence {
            guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: today)?.start,
                  let firstWeek = cal.dateInterval(of: .weekOfYear, for: startDay)?.start
            else { return 0 }
            var streak = completions(inWeekOf: thisWeek) >= goal ? 1 : 0
            var week = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek)!
            while week >= firstWeek, completions(inWeekOf: week) >= goal {
                streak += 1
                week = cal.date(byAdding: .weekOfYear, value: -1, to: week)!
            }
            return streak
        }

        var day = today
        if isDue(on: day) && !isDone(on: day) {
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        var streak = 0
        while day >= startDay {
            if isDue(on: day) {
                guard isDone(on: day) else { break }
                streak += 1
            }
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return streak
    }
}

/// One row per check-in. `completed` records whether the answer was Yes or No,
/// so the calendar can tell "logged, nothing done" apart from "not logged".
@Model
final class HabitLog {
    var date: Date
    var completed: Bool = true
    var habit: Habit?

    init(date: Date = .now, completed: Bool = true) {
        self.date = date
        self.completed = completed
    }
}

/// Score for one calendar day across all habits.
struct DaySummary {
    var due = 0
    var done = 0
    var logged = false

    init(day: Date, habits: [Habit]) {
        for habit in habits {
            if habit.log(on: day) != nil { logged = true }
            guard habit.isDue(on: day) else { continue }
            due += 1
            if habit.isDone(on: day) { done += 1 }
        }
    }

    /// 0…1 completion ratio, or nil when there's nothing to color.
    var fraction: Double? {
        guard logged, due > 0 else { return nil }
        return Double(done) / Double(due)
    }
}
