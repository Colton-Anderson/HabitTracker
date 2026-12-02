//
//  HabitTrackerApp.swift
//  HabitTracker
//
//  Created by Colton Anderson on 12/1/26.
//

import SwiftUI
import SwiftData

@main
struct HabitTrackerApp: App {
    var sharedModelContainer: ModelContainer = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedSampleData") {
            return SampleData.container
        }
        #endif

        let schema = Schema([
            Habit.self,
            HabitLog.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
