//
//  ContentView.swift
//  HabitTracker
//
//  Created by Colton Anderson on 12/1/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @AppStorage("appearance") private var appearance: Appearance = .system
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Calendar", systemImage: "calendar") {
                CalendarView()
            }
            Tab("Habits", systemImage: "checklist") {
                HabitListView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        // Keep the rolling week of reminders topped up each time the app opens.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Reminders.refresh(context: context) }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
