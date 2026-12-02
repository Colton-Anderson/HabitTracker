//
//  ContentView.swift
//  HabitTracker
//
//  Created by Colton Anderson on 12/1/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    @State private var showingAdd = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(habits) { habit in
                    HabitRow(habit: habit) { toggle(habit) }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(habits[index]) }
                }
            }
            .overlay {
                if habits.isEmpty {
                    ContentUnavailableView(
                        "No habits yet",
                        systemImage: "leaf",
                        description: Text("Tap + to add your first habit.")
                    )
                }
            }
            .navigationTitle("Today")
            .toolbar {
                Button { showingAdd = true } label: {
                    Image(systemName: "plus")
                }
            }
            .alert("New Habit", isPresented: $showingAdd) {
                TextField("e.g. Read 20 minutes", text: $newName)
                Button("Add") { addHabit() }
                Button("Cancel", role: .cancel) { newName = "" }
            }
        }
    }

    private func addHabit() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        context.insert(Habit(name: name))
        newName = ""
    }

    private func toggle(_ habit: Habit) {
        if let log = habit.logs.first(where: { Calendar.current.isDateInToday($0.date) }) {
            habit.logs.removeAll { $0 == log }
            context.delete(log)
        } else {
            habit.logs.append(HabitLog())
        }
    }
}

struct HabitRow: View {
    let habit: Habit
    let onToggle: () -> Void

    var body: some View {
        let done = habit.isDone()
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            Text(habit.name)
                .strikethrough(done, color: .secondary)

            Spacer()

            if habit.currentStreak > 0 {
                Label("\(habit.currentStreak)", systemImage: "flame.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Habit.self, inMemory: true)
}
