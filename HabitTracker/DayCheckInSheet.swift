//
//  DayCheckInSheet.swift
//  HabitTracker
//
//  Bottom sheet (the iOS take on the HTML side panel) for answering
//  Yes/No for each habit scheduled on a day.
//

import SwiftUI
import SwiftData

struct DayCheckInSheet: View {
    let day: Date
    let habits: [Habit]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [PersistentIdentifier: Bool] = [:]
    @State private var shown: [Habit] = []

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)

            if shown.isEmpty {
                ContentUnavailableView(
                    "Nothing scheduled",
                    systemImage: "calendar.badge.checkmark",
                    description: Text("None of your habits are due on this day.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { habit in
                            CheckInRow(habit: habit, day: day, isDone: binding(for: habit))
                            Divider().overlay(Theme.border)
                        }
                    }
                    .padding(.horizontal, 24)
                }
            }

            Divider().overlay(Theme.border)
            HStack(spacing: 12) {
                Button(shown.isEmpty ? "Close" : "Cancel") { dismiss() }
                    .buttonStyle(PanelButtonStyle())
                if !shown.isEmpty {
                    Button("Save") { save() }
                        .buttonStyle(PanelButtonStyle(primary: true))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(Theme.surface)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            shown = habits.filter { $0.appears(on: day) }
            for habit in shown { draft[habit.persistentModelID] = habit.isDone(on: day) }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                    .font(.system(size: 20, weight: .semibold))
                Text(Calendar.current.isDateInToday(day)
                     ? "Did you complete these habits today?"
                     : "Did you complete these habits?")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    private func binding(for habit: Habit) -> Binding<Bool> {
        Binding(
            get: { draft[habit.persistentModelID] ?? false },
            set: { draft[habit.persistentModelID] = $0 }
        )
    }

    private func save() {
        let start = Calendar.current.startOfDay(for: day)
        for habit in shown {
            let done = draft[habit.persistentModelID] ?? false
            if let log = habit.log(on: start) {
                log.completed = done
            } else {
                habit.logs.append(HabitLog(date: start, completed: done))
            }
        }
        context.saveAndRefreshReminders()
        dismiss()
    }
}

private struct CheckInRow: View {
    let habit: Habit
    let day: Date
    @Binding var isDone: Bool

    var body: some View {
        HStack(spacing: 12) {
            HabitIconTile(systemName: habit.icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer(minLength: 8)
            YesNoToggle(isOn: $isDone)
        }
        .padding(.vertical, 14)
    }

    private var detail: String {
        if case .timesPerWeek(let goal) = habit.cadence {
            return "\(habit.completions(inWeekOf: day)) of \(goal) this week"
        }
        return habit.cadence.summary
    }
}

/// Two-segment Yes/No control from the HTML design.
struct YesNoToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment("Yes", selected: isOn, color: Theme.success) { isOn = true }
            segment("No", selected: !isOn, color: Theme.danger) { isOn = false }
                .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 1) }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).strokeBorder(Theme.border))
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private func segment(_ title: String, selected: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selected ? Color.white : Theme.textMuted)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(selected ? color : Theme.surface)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
