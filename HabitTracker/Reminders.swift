//
//  Reminders.swift
//  HabitTracker
//
//  Progress reminders: "You have 6 hours left to complete today's habits.
//  You're at 2/5 right now!"
//
//  iOS local notifications have fixed text, so the X/Y in each message is
//  computed when the reminder is scheduled. Every save (and every app open)
//  reschedules all pending reminders, so the text always reflects the latest
//  check-ins. Once a day's habits are all done, that day's reminders are dropped.
//

import Foundation
import SwiftData
import UserNotifications

// MARK: - Settings

struct ReminderSettings: Equatable {
    static let enabledKey = "reminders.enabled"
    static let startKey = "reminders.startMinutes"
    static let deadlineKey = "reminders.deadlineMinutes"
    static let intervalKey = "reminders.intervalHours"

    static let defaultStart = 9 * 60       // 9:00 AM
    static let defaultDeadline = 22 * 60   // 10:00 PM
    static let defaultInterval = 3         // hours
    static let endOfDay = 24 * 60          // midnight deadline

    var enabled = false
    /// Minutes after midnight for the first reminder.
    var startMinutes = defaultStart
    /// Minutes after midnight by which habits should be done (1440 = midnight).
    var deadlineMinutes = defaultDeadline
    var intervalHours = defaultInterval

    static func load(from defaults: UserDefaults = .standard) -> ReminderSettings {
        ReminderSettings(
            enabled: defaults.bool(forKey: enabledKey),
            startMinutes: defaults.object(forKey: startKey) as? Int ?? defaultStart,
            deadlineMinutes: defaults.object(forKey: deadlineKey) as? Int ?? defaultDeadline,
            intervalHours: defaults.object(forKey: intervalKey) as? Int ?? defaultInterval
        )
    }

    var isValid: Bool { intervalHours > 0 && deadlineMinutes > startMinutes }
}

// MARK: - Planning (pure, testable)

struct PlannedReminder: Equatable {
    let id: String
    let fireDate: Date
    let body: String
}

enum ReminderPlanner {
    static let idPrefix = "progress-reminder-"
    static let title = "HabitGrid"

    /// Reminders to schedule for the next `days` days, earliest first.
    /// iOS keeps at most 64 pending local notifications, so this stops at `limit`.
    static func plan(
        habits: [Habit],
        settings: ReminderSettings,
        now: Date = .now,
        calendar cal: Calendar = .current,
        days: Int = 7,
        limit: Int = 60
    ) -> [PlannedReminder] {
        guard settings.enabled, settings.isValid else { return [] }
        var result: [PlannedReminder] = []
        let today = cal.startOfDay(for: now)
        let schedules = habits.map { $0.schedule(cal) }

        for offset in 0..<days {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let deadline = time(settings.deadlineMinutes, on: day, cal)
            else { continue }

            let summary = DaySummary(day: day, schedules: schedules)
            guard summary.due > 0, summary.done < summary.due else { continue }

            var minutes = settings.startMinutes
            while minutes < settings.deadlineMinutes {
                if let fire = time(minutes, on: day, cal), fire > now, fire < deadline {
                    let minutesLeft = Int((deadline.timeIntervalSince(fire) / 60).rounded())
                    result.append(PlannedReminder(
                        id: idPrefix + String(Int(fire.timeIntervalSince1970)),
                        fireDate: fire,
                        body: message(minutesLeft: minutesLeft, done: summary.done, due: summary.due)
                    ))
                    if result.count >= limit { return result }
                }
                minutes += settings.intervalHours * 60
            }
        }
        return result
    }

    static func message(minutesLeft: Int, done: Int, due: Int) -> String {
        "You have \(duration(minutesLeft)) left to complete today's habits. You're at \(done)/\(due) right now!"
    }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return m == 1 ? "1 minute" : "\(m) minutes"
        case (_, 0): return h == 1 ? "1 hour" : "\(h) hours"
        default:     return "\(h) hr \(m) min"
        }
    }

    /// Wall-clock time on `day` (DST-safe). 1440 means the following midnight.
    static func time(_ minutes: Int, on day: Date, _ cal: Calendar) -> Date? {
        if minutes >= ReminderSettings.endOfDay {
            return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: day))
        }
        return cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }
}

// MARK: - Scheduling

@MainActor
enum Reminders {
    /// Refreshes run one after another so overlapping saves can't leave stale reminders.
    private static var queue: Task<Void, Never>?

    /// Recompute and replace all pending progress reminders.
    static func refresh(context: ModelContext, now: Date = .now) {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let plan = ReminderPlanner.plan(habits: habits, settings: .load(), now: now)
        let previous = queue
        queue = Task {
            await previous?.value
            await apply(plan)
        }
    }

    /// Waits until any in-flight refresh has finished.
    static func waitForIdle() async {
        await queue?.value
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Pending progress reminders, soonest first.
    static func upcoming() async -> [(date: Date, body: String)] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(ReminderPlanner.idPrefix) }
            .compactMap { request in
                guard let trigger = request.trigger as? UNCalendarNotificationTrigger,
                      let date = trigger.nextTriggerDate() else { return nil }
                return (date, request.content.body)
            }
            .sorted { $0.date < $1.date }
    }

    private static func apply(_ plan: [PlannedReminder]) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(ReminderPlanner.idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        guard !plan.isEmpty else { return }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }

        for reminder in plan {
            let content = UNMutableNotificationContent()
            content.title = ReminderPlanner.title
            content.body = reminder.body
            content.sound = .default
            content.threadIdentifier = "progress"
            let parts = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(
                identifier: reminder.id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            )
            try? await center.add(request)
        }
    }
}

extension ModelContext {
    /// Save, then reschedule reminders so their progress counts stay current.
    func saveAndRefreshReminders() {
        try? save()
        Reminders.refresh(context: self)
    }
}
