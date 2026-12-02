//
//  StreakAndScoreTests.swift
//  HabitTrackerTests
//
//  Streak counting and the per-day score that colors the calendar.
//  Reference: Tue Dec 1, 2026 is "today" in these tests.
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct StreakTests {
    let f = Fixture()
    var today: Date { f.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: f.date(2026, 12, 1))! }

    @Test func noLogsMeansNoStreak() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 0)
    }

    @Test func todayNotYetLoggedDoesNotBreakStreak() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 28), through: f.date(2026, 11, 30))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 3)
    }

    @Test func todayDoneExtendsStreak() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 28), through: f.date(2026, 12, 1))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 4)
    }

    @Test func todayMarkedNoStillCountsAsInProgress() {
        // "No" today shouldn't wipe yesterday's streak until the day is over.
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 28), through: f.date(2026, 11, 30))
        f.log(habit, f.date(2026, 12, 1), done: false)
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 3)
    }

    @Test func missedDayBreaksStreak() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 20), through: f.date(2026, 11, 26))
        // Nov 27 missed
        f.logRange(habit, from: f.date(2026, 11, 28), through: f.date(2026, 11, 30))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 3)
    }

    @Test func noAnswerBreaksStreak() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 28))
        f.log(habit, f.date(2026, 11, 29), done: false)
        f.log(habit, f.date(2026, 11, 30))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 1)
    }

    @Test func offDaysDoNotBreakWeekdayStreak() {
        let habit = f.habit(.weekdays([2, 4, 6]), start: f.date(2026, 11, 1)) // M/W/F
        for day in [23, 25, 27, 30] { f.log(habit, f.date(2026, 11, day)) }
        // Tue Dec 1 isn't scheduled, weekend between Fri 27 and Mon 30 is skipped.
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 4)
    }

    @Test func intervalStreakOnlyChecksScheduledDays() {
        let habit = f.habit(.everyNDays(3), start: f.date(2026, 11, 22)) // 22, 25, 28, Dec 1
        for day in [22, 25, 28] { f.log(habit, f.date(2026, 11, day)) }
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 3)
    }

    @Test func streakStopsAtStartDate() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 29))
        // Logs before the start date (e.g. after moving it later) don't count.
        f.logRange(habit, from: f.date(2026, 11, 20), through: f.date(2026, 11, 30))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 2)
    }

    // MARK: Weekly goal

    @Test func weeklyStreakCountsWeeksMeetingGoal() {
        let habit = f.habit(.timesPerWeek(2), start: f.date(2026, 11, 1))
        // Weeks (Sun-start): Nov 15, Nov 22 met; this week (Nov 29) in progress with 1.
        for day in [16, 18, 23, 24, 30] { f.log(habit, f.date(2026, 11, day)) }
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 2)
        #expect(habit.streakUnit == "wk")
    }

    @Test func weeklyStreakIncludesCurrentWeekOnceMet() {
        let habit = f.habit(.timesPerWeek(2), start: f.date(2026, 11, 1))
        for day in [23, 24, 30] { f.log(habit, f.date(2026, 11, day)) }
        f.log(habit, f.date(2026, 12, 1))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 2)
    }

    @Test func weeklyStreakBreaksOnShortWeek() {
        let habit = f.habit(.timesPerWeek(2), start: f.date(2026, 11, 1))
        for day in [9, 10] { f.log(habit, f.date(2026, 11, day)) }                  // week of Nov 8 met
        f.log(habit, f.date(2026, 11, 16))                                          // week of Nov 15 short
        for day in [23, 24] { f.log(habit, f.date(2026, 11, day)) }                 // week of Nov 22 met
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 1)
    }
}

@MainActor
struct DaySummaryTests {
    let f = Fixture()
    var mon: Date { f.date(2026, 11, 30) }

    @Test func unloggedDayHasNoColor() {
        let a = f.habit(.daily, start: f.date(2026, 11, 1))
        let summary = DaySummary(day: mon, habits: [a], calendar: f.calendar)
        #expect(summary.due == 1)
        #expect(!summary.logged)
        #expect(summary.fraction == nil)
    }

    @Test func partialDayScoresFraction() {
        let a = f.habit(.daily, start: f.date(2026, 11, 1))
        let b = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(a, mon)
        f.log(b, mon, done: false)
        let summary = DaySummary(day: mon, habits: [a, b], calendar: f.calendar)
        #expect(summary.done == 1)
        #expect(summary.due == 2)
        #expect(summary.fraction == 0.5)
    }

    @Test func allNoIsZeroNotUnlogged() {
        let a = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(a, mon, done: false)
        #expect(DaySummary(day: mon, habits: [a], calendar: f.calendar).fraction == 0)
    }

    @Test func habitsNotDueAreLeftOutOfScore() {
        let daily = f.habit(.daily, start: f.date(2026, 11, 1))
        let tuesdays = f.habit(.weekdays([3]), start: f.date(2026, 11, 1))
        let notStarted = f.habit(.daily, start: f.date(2026, 12, 1))
        f.log(daily, mon)
        let summary = DaySummary(day: mon, habits: [daily, tuesdays, notStarted], calendar: f.calendar)
        #expect(summary.due == 1)
        #expect(summary.fraction == 1)
    }

    @Test func weeklyHabitPastGoalIsLeftOutOfScore() {
        let daily = f.habit(.daily, start: f.date(2026, 11, 1))
        let weekly = f.habit(.timesPerWeek(1), start: f.date(2026, 11, 1))
        f.log(weekly, f.date(2026, 11, 29)) // goal met Sunday
        f.log(daily, mon)
        let summary = DaySummary(day: mon, habits: [daily, weekly], calendar: f.calendar)
        #expect(summary.due == 1)
        #expect(summary.fraction == 1)
    }

    @Test func extraCheckInOnOffDayLogsButDoesNotScore() {
        let tuesdays = f.habit(.weekdays([3]), start: f.date(2026, 11, 1))
        f.log(tuesdays, mon)
        let summary = DaySummary(day: mon, habits: [tuesdays], calendar: f.calendar)
        #expect(summary.logged)
        #expect(summary.fraction == nil) // nothing was due
    }
}
