//
//  SettingsView.swift
//  HabitTracker
//

import SwiftUI
import SwiftData
import UIKit
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("appearance") private var appearance: Appearance = .system
    @AppStorage(ReminderSettings.enabledKey) private var enabled = false
    @AppStorage(ReminderSettings.startKey) private var startMinutes = ReminderSettings.defaultStart
    @AppStorage(ReminderSettings.deadlineKey) private var deadlineMinutes = ReminderSettings.defaultDeadline
    @AppStorage(ReminderSettings.intervalKey) private var intervalHours = ReminderSettings.defaultInterval

    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var upcoming: [(date: Date, body: String)] = []

    private let intervals = [1, 2, 3, 4, 6]
    private var isValid: Bool { deadlineMinutes > startMinutes }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Progress reminders", isOn: enabledBinding)
                    if enabled {
                        DatePicker("First reminder", selection: timeBinding($startMinutes),
                                   displayedComponents: .hourAndMinute)
                        DatePicker("Deadline", selection: deadlineBinding,
                                   displayedComponents: .hourAndMinute)
                        Picker("Repeat every", selection: $intervalHours) {
                            ForEach(intervals, id: \.self) { Text($0 == 1 ? "1 hour" : "\($0) hours").tag($0) }
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text(footer)
                        .foregroundStyle(enabled && !isValid ? Theme.danger : Theme.textMuted)
                }

                if enabled && authStatus == .denied {
                    Section {
                        Label("Notifications are turned off for HabitGrid in iOS Settings.",
                              systemImage: "bell.slash")
                            .foregroundStyle(Theme.danger)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }

                if enabled && (authStatus == .authorized || authStatus == .provisional || authStatus == .ephemeral) {
                    Section("Coming up") {
                        if upcoming.isEmpty {
                            Text(isValid ? "Nothing left to remind you about." : "—")
                                .foregroundStyle(Theme.textMuted)
                        }
                        ForEach(Array(upcoming.prefix(3).enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                    .font(.subheadline.weight(.semibold))
                                Text(item.body)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textMuted)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Settings")
            .task { await reload() }
            .onChange(of: [startMinutes, deadlineMinutes, intervalHours]) { refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await reload() } } // e.g. back from iOS Settings
            }
        }
    }

    private var footer: String {
        guard enabled else {
            return "Get nudges through the day with how many hours you have left and how many habits you've done."
        }
        guard isValid else { return "The deadline must be after the first reminder." }
        return "Reminders stop for the day once everything due is done."
    }

    // MARK: Bindings

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { enabled },
            set: { on in
                enabled = on
                Task {
                    if on { _ = await Reminders.requestPermission() }
                    refresh()
                }
            }
        )
    }

    /// Minutes-after-midnight ⇄ Date for a time-only picker.
    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                let m = minutes.wrappedValue % ReminderSettings.endOfDay
                return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now)!
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }

    /// Like `timeBinding`, but 12:00 AM means end of day (midnight tonight).
    private var deadlineBinding: Binding<Date> {
        let inner = timeBinding($deadlineMinutes)
        return Binding(
            get: { inner.wrappedValue },
            set: { date in
                inner.wrappedValue = date
                if deadlineMinutes == 0 { deadlineMinutes = ReminderSettings.endOfDay }
            }
        )
    }

    // MARK: Actions

    private func refresh() {
        Reminders.refresh(context: context)
        Task { await reload() }
    }

    private func reload() async {
        authStatus = await Reminders.authorizationStatus()
        await Reminders.waitForIdle()
        upcoming = await Reminders.upcoming()
    }
}

#Preview {
    SettingsView()
        .modelContainer(SampleData.container)
}
