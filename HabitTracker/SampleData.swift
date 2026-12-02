//
//  SampleData.swift
//  HabitTracker
//
//  In-memory demo data for SwiftUI previews and for launching the app
//  with the `-seedSampleData` argument (debug builds only; see HabitTrackerApp).
//

import Foundation
import SwiftData

enum SampleData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(
            for: Habit.self, HabitLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        populate(container.mainContext)
        return container
    }()

    static func populate(_ context: ModelContext) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let start = cal.date(byAdding: .day, value: -75, to: today)!

        let habits = [
            Habit(name: "Read 20 minutes", icon: "book.fill", cadence: .daily),
            Habit(name: "Gym", icon: "dumbbell.fill", cadence: .weekdays([2, 4, 6])),
            Habit(name: "Run", icon: "figure.run", cadence: .timesPerWeek(3)),
            Habit(name: "Drink 8 glasses of water", icon: "drop.fill", cadence: .daily),
            Habit(name: "Water the plants", icon: "leaf.fill", cadence: .everyNDays(3)),
        ]

        var seed: UInt64 = 42
        func roll() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 31)
        }

        for habit in habits {
            habit.createdAt = start
            context.insert(habit)
        }
        var day = start
        while day < today {
            for habit in habits where habit.appears(on: day) {
                if case .timesPerWeek = habit.cadence, !habit.isDue(on: day) { continue }
                habit.logs.append(HabitLog(date: day, completed: roll() < 0.7))
            }
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
    }
}
