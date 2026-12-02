//
//  CadenceTests.swift
//  HabitTrackerTests
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct CadenceTests {

    // MARK: Summaries

    @Test(arguments: [
        (Cadence.daily, "Every day"),
        (.weekdays(Set(1...7)), "Every day"),
        (.weekdays([2, 3, 4, 5, 6]), "Weekdays"),
        (.weekdays([1, 7]), "Weekends"),
        (.timesPerWeek(1), "Once a week"),
        (.timesPerWeek(3), "3× a week"),
        (.everyNDays(2), "Every other day"),
        (.everyNDays(5), "Every 5 days"),
    ])
    func summary(cadence: Cadence, expected: String) {
        #expect(cadence.summary == expected)
    }

    @Test func customWeekdaySummaryListsDaysInWeekOrder() {
        // Order of input shouldn't matter; output follows the locale's week.
        let summary = Cadence.weekdays([6, 2, 4]).summary
        let cal = Calendar.current
        let expected = cal.orderedWeekdays
            .filter { [2, 4, 6].contains($0) }
            .map { cal.shortWeekdaySymbols[$0 - 1] }
            .joined(separator: ", ")
        #expect(summary == expected)
    }

    @Test func orderedWeekdaysRespectsFirstWeekday() {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 1
        #expect(cal.orderedWeekdays == [1, 2, 3, 4, 5, 6, 7])
        cal.firstWeekday = 2
        #expect(cal.orderedWeekdays == [2, 3, 4, 5, 6, 7, 1])
    }

    // MARK: Storage round-trip

    @Test(arguments: [
        Cadence.daily,
        .weekdays([2, 4, 6]),
        .timesPerWeek(4),
        .everyNDays(3),
    ])
    func cadenceRoundTripsThroughHabit(cadence: Cadence) {
        let f = Fixture()
        let habit = f.habit(cadence, start: f.date(2026, 11, 1))
        #expect(habit.cadence == cadence)
    }

    @Test func switchingCadenceKeepsOtherSettings() {
        let f = Fixture()
        let habit = f.habit(.weekdays([2, 4]), start: f.date(2026, 11, 1))
        habit.cadence = .daily
        habit.cadence = .timesPerWeek(5)
        // Weekday selection survives switching away and back.
        habit.cadenceKind = Cadence.Kind.weekdays.rawValue
        #expect(habit.cadence == .weekdays([2, 4]))
        habit.cadenceKind = Cadence.Kind.weekly.rawValue
        #expect(habit.cadence == .timesPerWeek(5))
    }

    @Test func unknownStoredKindFallsBackToDaily() {
        let f = Fixture()
        let habit = f.habit(.everyNDays(3), start: f.date(2026, 11, 1))
        habit.cadenceKind = "fortnightly"
        #expect(habit.cadence == .daily)
    }
}
