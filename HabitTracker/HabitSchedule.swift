//
//  HabitSchedule.swift
//  HabitTracker
//
//  A read-only snapshot of one habit's schedule and check-ins, indexed by day.
//  Build it once and ask about many days: each question is a dictionary
//  lookup instead of a scan over every check-in the habit has ever had.
//

import Foundation

struct HabitSchedule {
    /// A stretch of days that used one cadence. `until` is exclusive; nil means "still current".
    struct Segment {
        let cadence: Cadence
        let from: Date
        let until: Date?
    }

    let calendar: Calendar
    /// First tracked day.
    let start: Date
    /// First day no longer tracked (the archive day), if archived.
    let end: Date?
    /// Archived-then-restored stretches (start-of-day bounds).
    let inactive: [(from: Date, until: Date)]
    /// Oldest first; the last one is the current cadence.
    let segments: [Segment]
    /// Start of day → answered Yes.
    private let checkIns: [Date: Bool]

    init(habit: Habit, calendar cal: Calendar) {
        calendar = cal
        let start = habit.startDay(in: cal)
        self.start = start
        end = habit.archivedAt.map { cal.startOfDay(for: $0) }
        inactive = habit.inactivePeriods.map { (cal.startOfDay(for: $0.from), cal.startOfDay(for: $0.until)) }

        var segments: [Segment] = []
        var from = start
        for period in habit.cadenceHistory.sorted(by: { $0.until < $1.until }) {
            let until = cal.startOfDay(for: period.until)
            guard until > from else { continue } // ended before tracking started
            segments.append(Segment(cadence: period.cadence, from: from, until: until))
            from = until
        }
        segments.append(Segment(cadence: habit.cadence, from: from, until: nil))
        self.segments = segments

        var index: [Date: Bool] = [:]
        for log in habit.logs {
            let day = cal.startOfDay(for: log.date)
            index[day] = (index[day] ?? false) || log.completed
        }
        checkIns = index
    }

    // MARK: Lookups

    private func day(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    /// Whether the habit is being tracked on this day: after start, not archived.
    func isTracked(_ date: Date) -> Bool {
        let d = day(date)
        guard d >= start, end.map({ d < $0 }) ?? true else { return false }
        return !inactive.contains { d >= $0.from && d < $0.until }
    }

    /// The cadence segment covering a (start-of-day) date.
    func segment(for d: Date) -> Segment {
        segments.first { $0.until.map { d < $0 } ?? true } ?? segments[segments.count - 1]
    }

    func hasCheckIn(on date: Date) -> Bool { checkIns[day(date)] != nil }

    func isDone(on date: Date) -> Bool { checkIns[day(date)] == true }

    /// Completions in the week containing `date`, optionally only those before `cutoff`.
    func completions(inWeekOf date: Date, before cutoff: Date? = nil) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        let end = cutoff.map { min(week.end, day($0)) } ?? week.end
        var count = 0
        var d = week.start
        while d < end {
            if checkIns[d] == true { count += 1 }
            d = calendar.date(byAdding: .day, value: 1, to: d)!
        }
        return count
    }

    // MARK: Rules

    /// Whether the habit counts toward the given day's score.
    func isDue(on date: Date) -> Bool {
        let d = day(date)
        guard isTracked(d) else { return false }
        let seg = segment(for: d)
        switch seg.cadence {
        case .daily:
            return true
        case .weekdays(let days):
            return days.contains(calendar.component(.weekday, from: d))
        case .everyNDays(let n):
            // Counted from when this cadence took effect.
            let offset = calendar.dateComponents([.day], from: seg.from, to: d).day ?? 0
            return offset % max(n, 1) == 0
        case .timesPerWeek(let n):
            // Due until the weekly goal has been met earlier in the week.
            return completions(inWeekOf: d, before: d) < n
        }
    }

    /// Whether the habit should be listed in the check-in sheet for a day.
    func appears(on date: Date) -> Bool {
        guard isTracked(date) else { return false }
        if case .timesPerWeek = segment(for: day(date)).cadence { return true } // extra sessions welcome
        return isDue(on: date) || hasCheckIn(on: date)
    }

    // MARK: Streaks

    /// Consecutive scheduled occurrences completed, counting back from `now`.
    /// Weekly-goal habits count consecutive weeks where the goal was met.
    /// Today (or this week) doesn't break the streak while it's still in progress.
    /// A streak doesn't carry across a switch between weekly-goal and day-based cadences.
    func streak(asOf now: Date) -> Int {
        let today = day(now)
        guard isTracked(today) else { return 0 }
        let current = segment(for: today)

        if case .timesPerWeek(let goal) = current.cadence {
            guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
                  let firstWeek = calendar.dateInterval(of: .weekOfYear, for: current.from)?.start
            else { return 0 }
            var streak = completions(inWeekOf: thisWeek) >= goal ? 1 : 0
            var week = calendar.date(byAdding: .weekOfYear, value: -1, to: thisWeek)!
            while week >= firstWeek, completions(inWeekOf: week) >= goal {
                streak += 1
                week = calendar.date(byAdding: .weekOfYear, value: -1, to: week)!
            }
            return streak
        }

        var d = today
        if isDue(on: d) && !isDone(on: d) {
            d = calendar.date(byAdding: .day, value: -1, to: d)!
        }
        var streak = 0
        while d >= start {
            if case .timesPerWeek = segment(for: d).cadence { break }
            if isDue(on: d) {
                guard isDone(on: d) else { break }
                streak += 1
            }
            d = calendar.date(byAdding: .day, value: -1, to: d)!
        }
        return streak
    }
}
