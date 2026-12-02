//
//  Cadence.swift
//  HabitTracker
//

import Foundation

/// How often a habit is expected to happen.
nonisolated enum Cadence: Equatable, Sendable {
    /// Every single day.
    case daily
    /// On specific days of the week. Uses `Calendar` weekday numbers (1 = Sunday … 7 = Saturday).
    case weekdays(Set<Int>)
    /// A number of times per week, on any days.
    case timesPerWeek(Int)
    /// Every N days, counted from the day the habit was created.
    case everyNDays(Int)

    enum Kind: String, CaseIterable, Identifiable {
        case daily, weekdays, weekly, interval
        var id: Self { self }

        var title: String {
            switch self {
            case .daily: "Daily"
            case .weekdays: "Days"
            case .weekly: "Weekly"
            case .interval: "Interval"
            }
        }
    }

    /// Rebuild from stored fields; unknown kinds fall back to daily.
    init(kind: String, weekdays: [Int], timesPerWeek: Int, interval: Int) {
        switch Kind(rawValue: kind) ?? .daily {
        case .daily: self = .daily
        case .weekdays: self = .weekdays(Set(weekdays))
        case .weekly: self = .timesPerWeek(timesPerWeek)
        case .interval: self = .everyNDays(interval)
        }
    }

    var kind: Kind {
        switch self {
        case .daily: .daily
        case .weekdays: .weekdays
        case .timesPerWeek: .weekly
        case .everyNDays: .interval
        }
    }

    static let workdays: Set<Int> = [2, 3, 4, 5, 6]
    static let weekends: Set<Int> = [1, 7]

    /// Short, human-readable description, e.g. "Mon, Wed, Fri" or "3× a week".
    var summary: String {
        switch self {
        case .daily:
            return "Every day"
        case .weekdays(let days):
            if days.count == 7 { return "Every day" }
            if days == Self.workdays { return "Weekdays" }
            if days == Self.weekends { return "Weekends" }
            let cal = Calendar.current
            return cal.orderedWeekdays
                .filter(days.contains)
                .map { cal.shortWeekdaySymbols[$0 - 1] }
                .joined(separator: ", ")
        case .timesPerWeek(let n):
            return n == 1 ? "Once a week" : "\(n)× a week"
        case .everyNDays(let n):
            return n == 2 ? "Every other day" : "Every \(n) days"
        }
    }

    /// Longer explanation shown under the cadence picker.
    var explanation: String {
        switch self {
        case .daily:
            "Scheduled every day."
        case .weekdays(let days):
            days.isEmpty ? "Pick at least one day." : "Scheduled on the days you pick."
        case .timesPerWeek(let n):
            "Shows up every day until you've done it \(n) \(n == 1 ? "time" : "times") that week."
        case .everyNDays(let n):
            "Scheduled every \(n) days, counting from the start date."
        }
    }
}

nonisolated extension Calendar {
    /// Weekday numbers (1…7) in display order for the user's locale.
    var orderedWeekdays: [Int] {
        (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 }
    }

    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date))!
    }
}
