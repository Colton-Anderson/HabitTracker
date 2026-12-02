//
//  HistoryAndArchiveTests.swift
//  HabitTrackerTests
//
//  Changing a habit's cadence must not rewrite past days, and archiving must
//  keep history while stopping the schedule.
//  Reference: Tue Dec 1, 2026 is "today". Nov 30 is a Monday.
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct CadenceHistoryTests {
    let f = Fixture()
    var today: Date { f.date(2026, 12, 1) }

    func due(_ habit: Habit, _ month: Int, _ day: Int) -> Bool {
        habit.isDue(on: f.date(2026, month, day), calendar: f.calendar)
    }

    @Test func pastDaysKeepTheOldCadence() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.changeCadence(to: .weekdays([2]), from: today, calendar: f.calendar) // Mondays from Dec 1
        #expect(due(habit, 11, 27))   // Fri, was daily
        #expect(due(habit, 11, 29))   // Sun, was daily
        #expect(!due(habit, 12, 1))   // Tue, new cadence
        #expect(!due(habit, 12, 4))   // Fri
        #expect(due(habit, 12, 7))    // Mon
        #expect(habit.cadence(on: f.date(2026, 11, 27), calendar: f.calendar) == .daily)
        #expect(habit.cadence(on: f.date(2026, 12, 7), calendar: f.calendar) == .weekdays([2]))
    }

    @Test func pastScoresDoNotChange() {
        let habit = f.habit(.weekdays([2, 4, 6]), start: f.date(2026, 11, 1))
        let fri = f.date(2026, 11, 27)
        f.log(habit, fri)
        let before = DaySummary(day: fri, habits: [habit], calendar: f.calendar)
        habit.changeCadence(to: .weekdays([3]), from: today, calendar: f.calendar) // Tuesdays only
        let after = DaySummary(day: fri, habits: [habit], calendar: f.calendar)
        #expect(before.fraction == 1)
        #expect(after.fraction == 1)
        #expect(after.due == before.due)
    }

    @Test func severalChangesInOneDayRecordOnlyTheOriginal() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.changeCadence(to: .everyNDays(2), from: today, calendar: f.calendar)
        habit.changeCadence(to: .timesPerWeek(3), from: today, calendar: f.calendar)
        #expect(habit.cadenceHistory.count == 1)
        #expect(habit.cadenceHistory.first?.cadence == .daily)
        #expect(habit.cadence == .timesPerWeek(3))
    }

    @Test func successiveChangesBuildHistoryInOrder() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.changeCadence(to: .weekdays([2, 4, 6]), from: f.date(2026, 11, 10), calendar: f.calendar)
        habit.changeCadence(to: .weekdays([3]), from: f.date(2026, 11, 20), calendar: f.calendar)
        #expect(habit.cadence(on: f.date(2026, 11, 5), calendar: f.calendar) == .daily)
        #expect(habit.cadence(on: f.date(2026, 11, 15), calendar: f.calendar) == .weekdays([2, 4, 6]))
        #expect(habit.cadence(on: f.date(2026, 11, 25), calendar: f.calendar) == .weekdays([3]))
        #expect(due(habit, 11, 8))   // Sun, daily
        #expect(!due(habit, 11, 15)) // Sun, M/W/F
        #expect(due(habit, 11, 16))  // Mon, M/W/F
        #expect(!due(habit, 11, 23)) // Mon, Tue only
        #expect(due(habit, 11, 24))  // Tue
    }

    @Test func noHistoryWhenNothingHappenedYet() {
        let habit = f.habit(.daily, start: today)
        habit.changeCadence(to: .weekdays([3]), from: today, calendar: f.calendar)
        #expect(habit.cadenceHistory.isEmpty)
        habit.changeCadence(to: .weekdays([3]), from: f.date(2026, 12, 5), calendar: f.calendar) // same cadence
        #expect(habit.cadenceHistory.isEmpty)
    }

    @Test func historyBeforeStartDateIsIgnored() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.changeCadence(to: .weekdays([2]), from: f.date(2026, 11, 10), calendar: f.calendar)
        habit.startDate = f.date(2026, 11, 20) // moved later than the change
        #expect(!due(habit, 11, 20)) // Fri: Mondays-only applies from start
        #expect(due(habit, 11, 23))  // Mon
    }

    @Test func intervalCountsFromWhenItTookEffect() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.changeCadence(to: .everyNDays(3), from: today, calendar: f.calendar)
        let result = (1...7).map { due(habit, 12, $0) }
        #expect(result == [true, false, false, true, false, false, true])
    }

    @Test func streakCarriesAcrossDayBasedChanges() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 25), through: today)
        habit.changeCadence(to: .weekdays([2, 3]), from: today, calendar: f.calendar) // Mon, Tue
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 7)
    }

    @Test func streakDoesNotMixWeeklyGoalsWithDays() {
        let habit = f.habit(.timesPerWeek(1), start: f.date(2026, 11, 1))
        for day in [2, 9, 16, 23] { f.log(habit, f.date(2026, 11, day)) } // goal met 4 weeks
        habit.changeCadence(to: .daily, from: today, calendar: f.calendar)
        f.log(habit, today)
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 1)
    }
}

@MainActor
struct ArchiveTests {
    let f = Fixture()
    var today: Date { f.date(2026, 12, 1) }
    func at(_ hour: Int, on day: Date) -> Date {
        f.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    @Test func archivingStopsScheduleButKeepsHistory() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(habit, f.date(2026, 11, 30))
        habit.setArchived(true, now: at(15, on: today), calendar: f.calendar)

        #expect(habit.isArchived)
        #expect(habit.isDue(on: f.date(2026, 11, 30), calendar: f.calendar))
        #expect(DaySummary(day: f.date(2026, 11, 30), habits: [habit], calendar: f.calendar).fraction == 1)
        #expect(!habit.isDue(on: today, calendar: f.calendar))
        #expect(!habit.appears(on: f.date(2026, 12, 2), calendar: f.calendar))
        #expect(habit.appears(on: f.date(2026, 11, 29), calendar: f.calendar))
        #expect(habit.streak(asOf: today, calendar: f.calendar) == 0)
    }

    @Test func restoringSkipsTheArchivedStretch() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        f.logRange(habit, from: f.date(2026, 11, 1), through: f.date(2026, 11, 9))
        habit.setArchived(true, now: at(20, on: f.date(2026, 11, 10)), calendar: f.calendar)
        habit.setArchived(false, now: at(8, on: f.date(2026, 11, 20)), calendar: f.calendar)

        #expect(!habit.isArchived)
        #expect(habit.inactivePeriods.count == 1)
        #expect(!habit.isDue(on: f.date(2026, 11, 10), calendar: f.calendar))
        #expect(!habit.isDue(on: f.date(2026, 11, 19), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 20), calendar: f.calendar))
        #expect(habit.isDue(on: f.date(2026, 11, 9), calendar: f.calendar))

        // The gap isn't a missed day, so the streak runs straight through it.
        f.logRange(habit, from: f.date(2026, 11, 20), through: f.date(2026, 11, 22))
        #expect(habit.streak(asOf: at(9, on: f.date(2026, 11, 22)), calendar: f.calendar) == 12)
    }

    @Test func archiveAndRestoreSameDayLosesNothing() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.setArchived(true, now: at(9, on: today), calendar: f.calendar)
        habit.setArchived(false, now: at(10, on: today), calendar: f.calendar)
        #expect(habit.inactivePeriods.isEmpty)
        #expect(habit.isDue(on: today, calendar: f.calendar))
    }

    @Test func archivingTwiceKeepsOriginalDate() {
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        habit.setArchived(true, now: at(9, on: f.date(2026, 11, 20)), calendar: f.calendar)
        habit.setArchived(true, now: at(9, on: today), calendar: f.calendar)
        #expect(habit.archivedAt == at(9, on: f.date(2026, 11, 20)))
    }

    @Test func archivedHabitsGetNoReminders() {
        let active = f.habit(.daily, start: f.date(2026, 11, 1))
        let archived = f.habit(.daily, start: f.date(2026, 11, 1))
        archived.setArchived(true, now: at(6, on: today), calendar: f.calendar)
        let settings = ReminderSettings(enabled: true, startMinutes: 9 * 60, deadlineMinutes: 22 * 60, intervalHours: 3)
        let plan = ReminderPlanner.plan(habits: [active, archived], settings: settings,
                                        now: at(7, on: today), calendar: f.calendar, days: 1)
        #expect(plan.first?.body.hasSuffix("You're at 0/1 right now!") == true)
        #expect(ReminderPlanner.plan(habits: [archived], settings: settings,
                                     now: at(7, on: today), calendar: f.calendar).isEmpty)
    }
}
