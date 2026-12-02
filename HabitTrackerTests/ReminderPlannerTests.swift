//
//  ReminderPlannerTests.swift
//  HabitTrackerTests
//
//  Which reminders get scheduled, when, and what they say.
//  Reference: Tue Dec 1, 2026.
//

import Foundation
import Testing
@testable import HabitTracker

@MainActor
struct ReminderPlannerTests {
    let f = Fixture()

    /// 9 AM – 10 PM every 3 hours → 9, 12, 3, 6, 9 PM.
    var settings: ReminderSettings {
        ReminderSettings(enabled: true, startMinutes: 9 * 60, deadlineMinutes: 22 * 60, intervalHours: 3)
    }

    func at(_ hour: Int, _ minute: Int = 0, on day: Date) -> Date {
        f.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    func plan(_ habits: [Habit], _ settings: ReminderSettings? = nil, now: Date, days: Int = 1, limit: Int = 60) -> [PlannedReminder] {
        ReminderPlanner.plan(habits: habits, settings: settings ?? self.settings,
                             now: now, calendar: f.calendar, days: days, limit: limit)
    }

    // MARK: Timing

    @Test func schedulesAtIntervalsUntilDeadline() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        let result = plan([habit], now: at(7, on: tue))
        #expect(result.map(\.fireDate) == [9, 12, 15, 18, 21].map { at($0, on: tue) })
    }

    @Test func skipsTimesAlreadyPassed() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        let result = plan([habit], now: at(12, on: tue)) // exactly noon: noon is past
        #expect(result.map(\.fireDate) == [15, 18, 21].map { at($0, on: tue) })
    }

    @Test func coversFollowingDays() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        let result = plan([habit], now: at(23, on: tue), days: 3)
        #expect(result.count == 10) // today is over; Wed + Thu × 5
        #expect(result.first?.fireDate == at(9, on: f.date(2026, 12, 2)))
    }

    @Test func respectsLimitKeepingEarliest() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        let result = plan([habit], now: at(7, on: tue), days: 7, limit: 7)
        #expect(result.count == 7)
        #expect(result.first?.fireDate == at(9, on: tue))
        #expect(result.last?.fireDate == at(12, on: f.date(2026, 12, 2)))
    }

    @Test func midnightDeadline() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        var s = settings
        s.startMinutes = 20 * 60
        s.deadlineMinutes = ReminderSettings.endOfDay
        s.intervalHours = 2
        let result = plan([habit], s, now: at(7, on: tue))
        #expect(result.map(\.fireDate) == [20, 22].map { at($0, on: tue) })
        #expect(result.first?.body.contains("4 hours left") == true)
        #expect(result.last?.body.contains("2 hours left") == true)
    }

    @Test func hoursLeftUsesRealTimeAcrossDaylightSaving() {
        // Sun Nov 1, 2026 has 25 hours in New York; 12 AM → 10 PM is 23 real hours.
        let sun = f.date(2026, 11, 1)
        let habit = f.habit(.daily, start: f.date(2026, 10, 1))
        var s = settings
        s.startMinutes = 0
        s.intervalHours = 24
        let result = plan([habit], s, now: at(23, on: f.date(2026, 10, 31)), days: 2)
        #expect(result.first?.fireDate == sun)
        #expect(result.first?.body.contains("23 hours left") == true)
    }

    // MARK: When not to remind

    @Test func nothingWhenDisabledOrInvalid() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        var off = settings
        off.enabled = false
        #expect(plan([habit], off, now: at(7, on: tue)).isEmpty)

        var backwards = settings
        backwards.deadlineMinutes = 8 * 60 // before the 9 AM start
        #expect(plan([habit], backwards, now: at(7, on: tue)).isEmpty)
    }

    @Test func nothingOnDaysWithNothingDue() {
        let tue = f.date(2026, 12, 1)
        let mondays = f.habit(.weekdays([2]), start: f.date(2026, 11, 1))
        #expect(plan([mondays], now: at(7, on: tue)).isEmpty)
        #expect(plan([], now: at(7, on: tue)).isEmpty)
    }

    @Test func stopsForTheDayOnceEverythingIsDone() {
        let tue = f.date(2026, 12, 1)
        let a = f.habit(.daily, start: f.date(2026, 11, 1))
        let b = f.habit(.daily, start: f.date(2026, 11, 1))
        f.log(a, tue)
        f.log(b, tue)
        let result = plan([a, b], now: at(10, on: tue), days: 2)
        #expect(result.allSatisfy { !f.calendar.isDate($0.fireDate, inSameDayAs: tue) })
        #expect(result.first?.fireDate == at(9, on: f.date(2026, 12, 2)))
    }

    // MARK: Message

    @Test func messageShowsHoursLeftAndProgress() {
        let tue = f.date(2026, 12, 1)
        let habits = (0..<5).map { _ in f.habit(.daily, start: f.date(2026, 11, 1)) }
        f.log(habits[0], tue)
        f.log(habits[1], tue)
        f.log(habits[2], tue, done: false)
        let first = plan(habits, now: at(14, on: tue)).first
        #expect(first?.fireDate == at(15, on: tue))
        #expect(first?.body == "You have 7 hours left to complete today's habits. You're at 2/5 right now!")
    }

    @Test func progressCountsOnlyWhatIsDueThatDay() {
        let tue = f.date(2026, 12, 1)
        let daily = f.habit(.daily, start: f.date(2026, 11, 1))
        let mondays = f.habit(.weekdays([2]), start: f.date(2026, 11, 1))
        let result = plan([daily, mondays], now: at(7, on: tue))
        #expect(result.first?.body.hasSuffix("You're at 0/1 right now!") == true)
    }

    @Test(arguments: [
        (1, "1 minute"), (45, "45 minutes"), (60, "1 hour"),
        (180, "3 hours"), (90, "1 hr 30 min"), (125, "2 hr 5 min"),
    ])
    func durationText(minutes: Int, expected: String) {
        #expect(ReminderPlanner.duration(minutes) == expected)
    }

    @Test func idsAreUniqueAndPrefixed() {
        let tue = f.date(2026, 12, 1)
        let habit = f.habit(.daily, start: f.date(2026, 11, 1))
        let result = plan([habit], now: at(7, on: tue), days: 7)
        #expect(Set(result.map(\.id)).count == result.count)
        #expect(result.allSatisfy { $0.id.hasPrefix(ReminderPlanner.idPrefix) })
    }

    @Test func settingsLoadDefaultsWhenUnset() {
        let defaults = UserDefaults(suiteName: "ReminderPlannerTests")!
        defaults.removePersistentDomain(forName: "ReminderPlannerTests")
        #expect(ReminderSettings.load(from: defaults) == ReminderSettings())
        defaults.set(true, forKey: ReminderSettings.enabledKey)
        defaults.set(480, forKey: ReminderSettings.startKey)
        let loaded = ReminderSettings.load(from: defaults)
        #expect(loaded.enabled)
        #expect(loaded.startMinutes == 480)
        #expect(loaded.deadlineMinutes == ReminderSettings.defaultDeadline)
    }
}
