//
//  TestSupport.swift
//  HabitTrackerTests
//
//  Shared fixtures: a fixed calendar (so results don't depend on the
//  machine's time zone or locale) and an in-memory SwiftData store.
//

import Foundation
import SwiftData
@testable import HabitTracker

/// Builds habits and dates against a fixed Gregorian calendar.
/// New York is used on purpose: it has daylight-saving changes
/// (e.g. Nov 1, 2026 is a 25-hour day).
@MainActor
struct Fixture {
    let calendar: Calendar
    let context: ModelContext
    private let container: ModelContainer

    init(firstWeekday: Int = 1, timeZone: String = "America/New_York") {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZone)!
        cal.firstWeekday = firstWeekday
        calendar = cal

        container = try! ModelContainer(
            for: Habit.self, HabitLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = container.mainContext
    }

    /// Midnight on the given day in the fixture's time zone.
    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// A habit whose first tracked day is `start`.
    func habit(_ cadence: Cadence, start: Date) -> Habit {
        let habit = Habit(name: "Test", cadence: cadence)
        // Set directly (not via init) so it's normalized in the fixture's
        // time zone rather than the machine's.
        habit.startDate = calendar.startOfDay(for: start)
        context.insert(habit)
        return habit
    }

    /// Records a check-in the same way the app does (at start of day).
    func log(_ habit: Habit, _ day: Date, done: Bool = true) {
        habit.logs.append(HabitLog(date: calendar.startOfDay(for: day), completed: done))
    }

    /// Logs every day in `first...last` as done.
    func logRange(_ habit: Habit, from first: Date, through last: Date) {
        var day = first
        while day <= last {
            log(habit, day)
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
    }
}
