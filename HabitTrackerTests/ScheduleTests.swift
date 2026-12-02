//
//  ScheduleTests.swift
//  HabitTrackerTests
//
//  Which days a habit is due on, and when it shows in the check-in sheet.
//  Reference: Nov 30, 2026 is a Monday.
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct ScheduleTests {

    // MARK: Start date

    @Test func notDueBeforeStartDate() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 10))
        #expect(!habit.isDue(on: f.date(2026, 11, 9), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 10), calendar: f.calendar))
        #expect(!habit.appears(on: f.date(2026, 11, 9), calendar: f.calendar))
    }

    @Test func startDateIgnoresTimeOfDay() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 10))
        let lateEvening = f.calendar.date(bySettingHour: 23, minute: 30, second: 0, of: f.date(2026, 11, 10))!
        #expect(habit.isDue(on: lateEvening, calendar: f.calendar))
    }

    @Test func withoutStartDateHabitStartsOnCreationDay() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.startDate = nil
        habit.createdAt = f.calendar.date(bySettingHour: 15, minute: 0, second: 0, of: f.date(2026, 11, 20))!
        #expect(!habit.isDue(on: f.date(2026, 11, 19), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 20), calendar: f.calendar))
    }

    @Test func backfilledStartDateMakesEarlierDaysDue() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.createdAt = f.date(2026, 12, 1) // created later than the start
        #expect(habit.isDue(on: f.date(2026, 11, 5), calendar: f.calendar))
    }

    // MARK: Cadences

    @Test func dailyIsDueEveryDay() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        for day in 1...30 {
            #expect(habit.isDue(on: f.date(2026, 11, day), calendar: f.calendar))
        }
    }

    @Test func weekdaysOnlyDueOnChosenDays() {
        let f = Fixture()
        let habit = f.habit(.weekdays([2, 4, 6]), start: f.date(2026, 11, 1)) // Mon, Wed, Fri
        // Week of Sun Nov 29 – Sat Dec 5
        let due = (29...30).map { f.date(2026, 11, $0) } + (1...5).map { f.date(2026, 12, $0) }
        let result = due.map { habit.isDue(on: $0, calendar: f.calendar) }
        //                Sun    Mon   Tue    Wed   Thu    Fri   Sat
        #expect(result == [false, true, false, true, false, true, false])
    }

    @Test func emptyWeekdaySetIsNeverDue() {
        let f = Fixture()
        let habit = f.habit(.weekdays([]), start: f.date(2026, 11, 1))
        #expect(!habit.isDue(on: f.date(2026, 11, 2), calendar: f.calendar))
    }

    @Test func everyNDaysCountsFromStartDate() {
        let f = Fixture()
        let habit = f.habit(.everyNDays(3), start: f.date(2026, 11, 10))
        let result = (10...19).map { habit.isDue(on: f.date(2026, 11, $0), calendar: f.calendar) }
        #expect(result == [true, false, false, true, false, false, true, false, false, true])
    }

    @Test func everyNDaysSurvivesDaylightSavingChange() {
        // US clocks fall back on Sun Nov 1, 2026 (a 25-hour day).
        let f = Fixture()
        let habit = f.habit(.everyNDays(2), start: f.date(2026, 10, 30))
        #expect(habit.isDue(on: f.date(2026, 10, 30), calendar: f.calendar))
        #expect(!habit.isDue(on: f.date(2026, 10, 31), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 1), calendar: f.calendar))
        #expect(!habit.isDue(on: f.date(2026, 11, 2), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 3), calendar: f.calendar))
    }

    @Test func everyNDaysSurvivesSpringForward() {
        // US clocks spring forward on Sun Mar 8, 2026 (a 23-hour day).
        let f = Fixture()
        let habit = f.habit(.everyNDays(7), start: f.date(2026, 3, 1))
        #expect(habit.isDue(on: f.date(2026, 3, 8), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 3, 15), calendar: f.calendar))
        #expect(!habit.isDue(on: f.date(2026, 3, 14), calendar: f.calendar))
    }

    // MARK: Weekly goal

    @Test func weeklyGoalIsDueUntilMetThenNot() {
        let f = Fixture() // weeks start Sunday
        let habit = f.habit(.timesPerWeek(2), start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 30)) // Mon
        f.log(habit, f.date(2026, 12, 1))  // Tue → goal met

        #expect(habit.isDue(on: f.date(2026, 11, 29), calendar: f.calendar)) // Sun, 0 so far
        #expect(habit.isDue(on: f.date(2026, 11, 30), calendar: f.calendar)) // Mon, the day itself counts
        #expect(habit.isDue(on: f.date(2026, 12, 1), calendar: f.calendar))  // Tue, 1 before it
        #expect(!habit.isDue(on: f.date(2026, 12, 2), calendar: f.calendar)) // Wed, goal already met
        #expect(!habit.isDue(on: f.date(2026, 12, 5), calendar: f.calendar)) // Sat
        #expect(habit.isDue(on: f.date(2026, 12, 6), calendar: f.calendar))  // next Sun, new week
    }

    @Test func weeklyGoalIgnoresNoAnswers() {
        let f = Fixture()
        let habit = f.habit(.timesPerWeek(1), start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 30), done: false)
        #expect(habit.isDue(on: f.date(2026, 12, 1), calendar: f.calendar))
    }

    @Test func weeklyGoalUsesLocaleFirstWeekday() {
        // With Monday-first weeks, Sunday Nov 29 belongs to the week of Nov 23.
        let f = Fixture(firstWeekday: 2)
        let habit = f.habit(.timesPerWeek(1), start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 28)) // Sat
        #expect(!habit.isDue(on: f.date(2026, 11, 29), calendar: f.calendar)) // Sun, same week
        #expect(habit.isDue(on: f.date(2026, 11, 30), calendar: f.calendar))  // Mon, new week

        let sundayFirst = Fixture(firstWeekday: 1)
        let other = sundayFirst.habit(.timesPerWeek(1), start: sundayFirst.date(2026, 11, 1))
        sundayFirst.log(other, sundayFirst.date(2026, 11, 28))
        #expect(other.isDue(on: sundayFirst.date(2026, 11, 29), calendar: sundayFirst.calendar))
    }

    @Test func completionsCountsWholeWeekOrBeforeCutoff() {
        let f = Fixture()
        let habit = f.habit(.timesPerWeek(5), start: f.date(2026, 11, 1))
        for day in [29, 30] { f.log(habit, f.date(2026, 11, day)) }
        f.log(habit, f.date(2026, 12, 2))
        f.log(habit, f.date(2026, 12, 3), done: false)
        f.log(habit, f.date(2026, 12, 6)) // next week
        let wed = f.date(2026, 12, 2)
        #expect(habit.completions(inWeekOf: wed, calendar: f.calendar) == 3)
        #expect(habit.completions(inWeekOf: wed, before: wed, calendar: f.calendar) == 2)
    }

    // MARK: Check-in sheet

    @Test func weeklyHabitAlwaysAppearsAfterStart() {
        let f = Fixture()
        let habit = f.habit(.timesPerWeek(1), start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 29))
        #expect(!habit.isDue(on: f.date(2026, 12, 1), calendar: f.calendar))
        #expect(habit.appears(on: f.date(2026, 12, 1), calendar: f.calendar))
    }

    @Test func offDayHabitAppearsOnlyIfAlreadyLogged() {
        let f = Fixture()
        let habit = f.habit(.weekdays([2]), start: f.date(2026, 11, 1)) // Mondays
        let tue = f.date(2026, 12, 1)
        #expect(!habit.appears(on: tue, calendar: f.calendar))
        f.log(habit, tue)
        #expect(habit.appears(on: tue, calendar: f.calendar))
    }

    @Test func logLookupMatchesAnyTimeThatDay() {
        let f = Fixture()
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 15))
        let noon = f.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: f.date(2026, 11, 15))!
        #expect(habit.isDone(on: noon, calendar: f.calendar))
        #expect(!habit.isDone(on: f.date(2026, 11, 16), calendar: f.calendar))
    }
}
