//
//  HabitListView.swift
//  HabitTracker
//
//  Manage habits: create, edit cadence, delete.
//

import SwiftUI
import SwiftData

struct HabitListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    @State private var editing: Habit?
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(habits) { habit in
                    Button { editing = habit } label: { HabitListRow(habit: habit) }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.surface)
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(habits[index]) }
                    context.saveAndRefreshReminders()
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .overlay {
                if habits.isEmpty {
                    ContentUnavailableView {
                        Label("No habits yet", systemImage: "leaf")
                    } description: {
                        Text("Create a habit and choose how often you want to do it.")
                    } actions: {
                        Button("New Habit") { adding = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Habits")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("New habit")
                }
            }
            .sheet(isPresented: $adding) { HabitEditorView(habit: nil) }
            .sheet(item: $editing) { HabitEditorView(habit: $0) }
        }
    }
}

private struct HabitListRow: View {
    let habit: Habit

    var body: some View {
        HStack(spacing: 12) {
            HabitIconTile(systemName: habit.icon, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(habit.cadence.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            let streak = habit.currentStreak
            if streak > 0 {
                Label("\(streak)\(habit.streakUnit)", systemImage: "flame.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityLabel("\(streak) \(habit.streakUnit == "wk" ? "week" : "day") streak")
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textMuted.opacity(0.6))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

#Preview {
    HabitListView()
        .modelContainer(SampleData.container)
}
