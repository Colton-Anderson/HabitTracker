//
//  PerformanceTests.swift
//  HabitTrackerTests
//
//  Guards against the calendar slowing down as history grows.
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct PerformanceTests {

    /// 10 habits with 3 years of daily check-ins (~11,000 rows): score a full
    /// month grid and compute every streak, the work one calendar render does.
    @Test func monthWithThreeYearsOfHistoryIsFast() {
        let f = Fixture()
        let start = f.date(2024, 1, 1)
        let end = f.date(2026, 12, 31)
        let cadences: [Cadence] = [.daily, .weekdays([2, 4, 6]), .timesPerWeek(3), .everyNDays(2), .daily]
        let habits = (0..<10).map { f.habit(cadences[$0 % cadences.count], start: start) }
        for habit in habits { f.logRange(habit, from: start, through: end) }

        let clock = ContinuousClock()
        var schedules: [HabitSchedule] = []
        let build = clock.measure { schedules = habits.map { $0.schedule(f.calendar) } }
        let month = clock.measure {
            for day in 1...31 {
                _ = DaySummary(day: f.date(2026, 12, day), schedules: schedules)
            }
        }
        let streaks = clock.measure {
            for schedule in schedules { _ = schedule.streak(asOf: end) }
        }
        let elapsed = build + month + streaks
        print("PERF build \(build), month \(month), streaks \(streaks)")
        print("PERF month render with 3y history: \(elapsed)")
        #expect(elapsed < .milliseconds(250))
    }
}
