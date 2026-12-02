//
//  HabitListView.swift
//  HabitTracker
//
//  Manage habits: create, edit cadence, archive, delete.
//

import SwiftUI
import SwiftData

struct HabitListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    @State private var editing: Habit?
    @State private var adding = false
    @State private var pendingDelete: Habit?

    private var active: [Habit] { habits.filter { !$0.isArchived } }
    private var archived: [Habit] { habits.filter(\.isArchived) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(active) { habit in
                        row(habit)
                            // First action is the full-swipe one: archive, the safe choice.
                            .swipeActions(edge: .trailing) {
                                Button("Archive", systemImage: "archivebox") { setArchived(habit, true) }
                                    .tint(.orange)
                                Button("Delete", systemImage: "trash") { pendingDelete = habit }
                                    .tint(Theme.danger)
                            }
                    }
                }
                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { habit in
                            row(habit)
                                .swipeActions(edge: .trailing) {
                                    Button("Restore", systemImage: "arrow.uturn.backward") { setArchived(habit, false) }
                                        .tint(Theme.accent)
                                    Button("Delete", systemImage: "trash") { pendingDelete = habit }
                                        .tint(Theme.danger)
                                }
                        }
                    } header: {
                        Text("Archived")
                    } footer: {
                        Text("Archived habits keep their history on your calendar but aren't scheduled or reminded.")
                    }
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
            .confirmationDialog(
                "Delete \u{201C}\(pendingDelete?.name ?? "")\u{201D} permanently?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible,
                presenting: pendingDelete
            ) { habit in
                Button("Delete Permanently", role: .destructive) {
                    context.delete(habit)
                    context.saveAndRefreshReminders()
                }
                if !habit.isArchived {
                    Button("Archive Instead") { setArchived(habit, true) }
                }
            } message: { _ in
                Text("This erases its check-in history from your calendar. Archiving keeps the history.")
            }
        }
    }

    private func row(_ habit: Habit) -> some View {
        Button { editing = habit } label: { HabitListRow(habit: habit) }
            .buttonStyle(.plain)
            .listRowBackground(Theme.surface)
    }

    private func setArchived(_ habit: Habit, _ archived: Bool) {
        withAnimation { habit.setArchived(archived) }
        context.saveAndRefreshReminders()
    }
}

private struct HabitListRow: View {
    let habit: Habit

    var body: some View {
        HStack(spacing: 12) {
            HabitIconTile(systemName: habit.icon, size: 40)
                .opacity(habit.isArchived ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(habit.cadence.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            let streak = habit.isArchived ? 0 : habit.currentStreak
            if let archivedAt = habit.archivedAt {
                Text("Archived \(archivedAt.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            } else if streak > 0 {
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
