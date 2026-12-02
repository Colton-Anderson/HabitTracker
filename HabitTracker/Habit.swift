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
    /// When the habit was archived. Archived habits stop being scheduled from
    /// that day on but keep their history; nil means active.
    var archivedAt: Date?
    /// Past stretches when the habit was archived and later restored.
    /// Those days aren't scheduled, so they don't count as missed.
    var inactivePeriods: [InactivePeriod] = []

    // The *current* cadence is stored as flat fields (each with a default) so
    // SwiftData can migrate existing stores. Read and write it through
    // `cadence`, or `changeCadence(to:)` to keep past days scored as they were.
    var cadenceKind: String = Cadence.Kind.daily.rawValue
    var cadenceWeekdays: [Int] = [2, 3, 4, 5, 6]
    var cadenceTimesPerWeek: Int = 3
    var cadenceInterval: Int = 2
    /// Earlier cadences, oldest first, each with the day it stopped applying.
    var cadenceHistory: [CadencePeriod] = []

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
            Cadence(kind: cadenceKind, weekdays: cadenceWeekdays,
                    timesPerWeek: cadenceTimesPerWeek, interval: cadenceInterval)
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

    /// Switch to a new cadence from `day` on. Days before `day` keep being
    /// scored with the cadence that applied at the time.
    func changeCadence(to newCadence: Cadence, from day: Date = .now, calendar cal: Calendar = .current) {
        let old = cadence
        guard newCadence != old else { return }
        let effective = cal.startOfDay(for: day)
        // Only record the old cadence if it actually applied to some past day,
        // and not twice for several edits on the same day.
        let alreadyEndedToday = cadenceHistory.last.map { $0.until >= effective } ?? false
        if effective > startDay(in: cal), !alreadyEndedToday {
            cadenceHistory.append(CadencePeriod(old, until: effective))
        }
        cadence = newCadence
    }

    var isArchived: Bool { archivedAt != nil }

    /// Archive (stop scheduling from `now`'s day) or restore (schedule again from
    /// `now`'s day; the archived stretch in between is left out, not missed).
    func setArchived(_ archived: Bool, now: Date = .now, calendar cal: Calendar = .current) {
        if archived {
            guard archivedAt == nil else { return }
            archivedAt = now
        } else {
            guard let archivedAt else { return }
            let from = cal.startOfDay(for: archivedAt)
            let until = cal.startOfDay(for: now)
            if until > from { inactivePeriods.append(InactivePeriod(from: from, until: until)) }
            self.archivedAt = nil
        }
    }

    // MARK: - Schedule
    //
    // The rules live in `HabitSchedule`, which indexes check-ins by day.
    // These wrappers build one per call, which is fine for one-off questions;
    // anything that asks about many days (calendar, streaks, reminders)
    // should build a schedule once and reuse it.

    func schedule(_ cal: Calendar = .current) -> HabitSchedule {
        HabitSchedule(habit: self, calendar: cal)
    }

    /// The first tracked day (start date if backfilled, otherwise creation day).
    func startDay(in cal: Calendar = .current) -> Date {
        cal.startOfDay(for: startDate ?? createdAt)
    }

    /// The check-in (yes or no) recorded for a day, if any.
    func log(on day: Date, calendar cal: Calendar = .current) -> HabitLog? {
        logs.first { cal.isDate($0.date, inSameDayAs: day) }
    }

    func isDone(on day: Date = .now, calendar cal: Calendar = .current) -> Bool {
        schedule(cal).isDone(on: day)
    }

    func completions(inWeekOf day: Date, before cutoff: Date? = nil, calendar cal: Calendar = .current) -> Int {
        schedule(cal).completions(inWeekOf: day, before: cutoff)
    }

    func isDue(on day: Date, calendar cal: Calendar = .current) -> Bool {
        schedule(cal).isDue(on: day)
    }

    func appears(on day: Date, calendar cal: Calendar = .current) -> Bool {
        schedule(cal).appears(on: day)
    }

    /// The cadence that applied on a given day.
    func cadence(on day: Date, calendar cal: Calendar = .current) -> Cadence {
        schedule(cal).segment(for: cal.startOfDay(for: day)).cadence
    }

    // MARK: - Streaks

    var streakUnit: String {
        if case .timesPerWeek = cadence { return "wk" }
        return "d"
    }

    var currentStreak: Int { streak() }

    func streak(asOf now: Date = .now, calendar cal: Calendar = .current) -> Int {
        schedule(cal).streak(asOf: now)
    }
}

/// A cadence that applied until (not including) `until`.
nonisolated struct CadencePeriod: Codable, Equatable, Sendable {
    var kind: String
    var weekdays: [Int]
    var timesPerWeek: Int
    var interval: Int
    var until: Date

    init(_ cadence: Cadence, until: Date) {
        kind = cadence.kind.rawValue
        weekdays = []
        timesPerWeek = 0
        interval = 0
        switch cadence {
        case .daily: break
        case .weekdays(let d): weekdays = d.sorted()
        case .timesPerWeek(let n): timesPerWeek = n
        case .everyNDays(let n): interval = n
        }
        self.until = until
    }

    var cadence: Cadence {
        Cadence(kind: kind, weekdays: weekdays, timesPerWeek: timesPerWeek, interval: interval)
    }
}

/// Days `from` (inclusive) to `until` (exclusive) when the habit wasn't tracked.
nonisolated struct InactivePeriod: Codable, Equatable, Sendable {
    var from: Date
    var until: Date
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

    /// Preferred when scoring many days: reuse one schedule per habit.
    init(day: Date, schedules: [HabitSchedule]) {
        for schedule in schedules {
            if schedule.hasCheckIn(on: day) { logged = true }
            guard schedule.isDue(on: day) else { continue }
            due += 1
            if schedule.isDone(on: day) { done += 1 }
        }
    }

    init(day: Date, habits: [Habit], calendar cal: Calendar = .current) {
        self.init(day: day, schedules: habits.map { $0.schedule(cal) })
    }

    /// 0…1 completion ratio, or nil when there's nothing to color.
    var fraction: Double? {
        guard logged, due > 0 else { return nil }
        return Double(done) / Double(due)
    }
}
