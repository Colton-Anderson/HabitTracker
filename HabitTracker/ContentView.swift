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

    var body: some View {
        TabView {
            Tab("Calendar", systemImage: "calendar") {
                CalendarView()
            }
            Tab("Habits", systemImage: "checklist") {
                HabitListView()
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
    }
}

#Preview {
    ContentView()
        .modelContainer(SampleData.container)
}
