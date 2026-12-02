//
//  HabitEditorView.swift
//  HabitTracker
//
//  Create or edit a habit: name, icon, and cadence.
//

import SwiftUI
import SwiftData

struct HabitEditorView: View {
    let habit: Habit?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var icon: String
    @State private var kind: Cadence.Kind
    @State private var weekdays: Set<Int>
    @State private var timesPerWeek: Int
    @State private var interval: Int
    @State private var backfill: Bool
    @State private var startDate: Date
    @State private var confirmingDelete = false

    init(habit: Habit?) {
        self.habit = habit
        _name = State(initialValue: habit?.name ?? "")
        _icon = State(initialValue: habit?.icon ?? HabitIcons.all[0])
        _kind = State(initialValue: habit?.cadence.kind ?? .daily)
        _weekdays = State(initialValue: Set(habit?.cadenceWeekdays ?? Cadence.workdays.sorted()))
        _timesPerWeek = State(initialValue: habit?.cadenceTimesPerWeek ?? 3)
        _interval = State(initialValue: habit?.cadenceInterval ?? 2)
        let cal = Calendar.current
        _backfill = State(initialValue: habit?.startDate != nil)
        _startDate = State(initialValue: habit?.startDay()
            ?? cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: .now))!)
    }

    private var cadence: Cadence {
        switch kind {
        case .daily: .daily
        case .weekdays: .weekdays(weekdays)
        case .weekly: .timesPerWeek(timesPerWeek)
        case .interval: .everyNDays(interval)
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !trimmedName.isEmpty && !(kind == .weekdays && weekdays.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Habit") {
                    TextField("e.g. Read 20 minutes", text: $name)
                        .textInputAutocapitalization(.sentences)
                }

                Section("Icon") {
                    IconPicker(selection: $icon)
                        .padding(.vertical, 4)
                }

                Section {
                    Picker("Repeat", selection: $kind.animation()) {
                        ForEach(Cadence.Kind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    cadenceDetail
                } header: {
                    Text("Cadence")
                } footer: {
                    Text(cadenceFooter)
                }

                Section {
                    Toggle("Backfill past days", isOn: $backfill.animation())
                    if backfill {
                        DatePicker("Start date", selection: $startDate,
                                   in: ...Date.now, displayedComponents: .date)
                    }
                } header: {
                    Text("Start")
                } footer: {
                    Text(startFooter)
                }

                if let habit {
                    Section {
                        if habit.isArchived {
                            Button("Restore Habit") { setArchived(false) }
                        } else {
                            Button("Archive Habit") { setArchived(true) }
                        }
                        Button("Delete Permanently", role: .destructive) { confirmingDelete = true }
                    } footer: {
                        Text(habit.isArchived
                             ? "Archived \(habit.archivedAt!.formatted(date: .abbreviated, time: .omitted)). Restoring schedules it again from today."
                             : "Archiving hides the habit and stops reminders, but keeps its history on your calendar.")
                    }
                }
            }
            .navigationTitle(habit == nil ? "New Habit" : "Edit Habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!canSave)
                }
            }
            .confirmationDialog("Delete \u{201C}\(trimmedName)\u{201D}?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Permanently", role: .destructive) {
                    if let habit { context.delete(habit) }
                    context.saveAndRefreshReminders()
                    dismiss()
                }
            } message: {
                Text("This erases its check-in history from your calendar. To keep the history, archive it instead.")
            }
        }
    }

    private var startFooter: String {
        guard backfill else {
            let created = habit?.createdAt ?? .now
            return Calendar.current.isDateInToday(created)
                ? "Tracking starts today."
                : "Tracking started \(created.formatted(date: .abbreviated, time: .omitted))."
        }
        return "Days from \(startDate.formatted(date: .abbreviated, time: .omitted)) onward count toward your calendar. Tap any past day to log it."
    }

    @ViewBuilder
    private var cadenceDetail: some View {
        switch kind {
        case .daily:
            EmptyView()
        case .weekdays:
            WeekdayPicker(selection: $weekdays)
            HStack {
                Button("Weekdays") { weekdays = Cadence.workdays }
                Button("Weekends") { weekdays = Cadence.weekends }
                Button("Every day") { weekdays = Set(1...7) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        case .weekly:
            Stepper("\(timesPerWeek)× per week", value: $timesPerWeek, in: 1...6)
        case .interval:
            Stepper(interval == 2 ? "Every other day" : "Every \(interval) days", value: $interval, in: 2...30)
        }
    }

    private var chosenStart: Date? {
        backfill ? Calendar.current.startOfDay(for: startDate) : nil
    }

    private var cadenceFooter: String {
        guard let habit, cadence != habit.cadence, habit.startDay() < Calendar.current.startOfDay(for: .now) else {
            return cadence.explanation
        }
        return cadence.explanation + " Applies from today; past days keep the old schedule."
    }

    private func setArchived(_ archived: Bool) {
        guard let habit else { return }
        habit.setArchived(archived)
        context.saveAndRefreshReminders()
        dismiss()
    }

    private func save() {
        if let habit {
            habit.name = trimmedName
            habit.icon = icon
            habit.startDate = chosenStart
            habit.changeCadence(to: cadence) // earlier days keep their old schedule
        } else {
            context.insert(Habit(name: trimmedName, icon: icon, cadence: cadence, startDate: chosenStart))
        }
        context.saveAndRefreshReminders()
        dismiss()
    }
}

/// Seven round toggles, one per weekday, in the locale's week order.
private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    private let cal = Calendar.current

    var body: some View {
        HStack(spacing: 6) {
            ForEach(cal.orderedWeekdays, id: \.self) { weekday in
                let on = selection.contains(weekday)
                Button {
                    if on { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(cal.veryShortWeekdaySymbols[weekday - 1])
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .foregroundStyle(on ? Color.white : Theme.text)
                        .background(on ? Theme.accent : Theme.bg, in: Circle())
                        .overlay(Circle().strokeBorder(on ? Theme.accent : Theme.border))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(cal.weekdaySymbols[weekday - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .padding(.vertical, 4)
    }
}

enum HabitIcons {
    static let all = [
        "checkmark.circle", "book.fill", "figure.run", "drop.fill",
        "bed.double.fill", "leaf.fill", "dumbbell.fill", "brain.head.profile",
        "pencil", "fork.knife", "pills.fill", "heart.fill",
        "music.note", "moon.stars.fill", "sun.max.fill", "figure.mind.and.body",
        "bicycle", "cup.and.saucer.fill", "dollarsign.circle.fill", "phone.down.fill",
        "laptopcomputer", "paintbrush.fill", "pawprint.fill", "house.fill",
    ]
}

private struct IconPicker: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
            ForEach(HabitIcons.all, id: \.self) { name in
                let on = name == selection
                Button { selection = name } label: {
                    Image(systemName: name)
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(on ? Color.white : Theme.accent)
                        .background(on ? Theme.accent : Theme.accent.opacity(0.1),
                                    in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

#Preview("New") {
    HabitEditorView(habit: nil)
        .modelContainer(SampleData.container)
}
