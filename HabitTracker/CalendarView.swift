//
//  CalendarView.swift
//  HabitTracker
//
//  Month grid colored by how many scheduled habits were completed each day.
//

import SwiftUI
import SwiftData

struct CalendarView: View {
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @AppStorage("appearance") private var appearance: Appearance = .system

    @State private var month = Calendar.current.startOfMonth(for: .now)
    @State private var selectedDay: SelectedDay?
    @State private var showingNewHabit = false

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                brandBar
                if activeHabits.isEmpty { emptyCard }
                VStack(spacing: 12) {
                    monthHeader
                    VStack(spacing: 6) {
                        weekdayHeader
                        let schedules = habits.map { $0.schedule() } // index once per render
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                                if let date { dayButton(date, schedules: schedules) } else { Color.clear.frame(height: 1) }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(monthSwipe)
                }
                legend
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .sheet(item: $selectedDay) { DayCheckInSheet(day: $0.date, habits: habits) }
        .sheet(isPresented: $showingNewHabit) { HabitEditorView(habit: nil) }
    }

    // MARK: - Sections

    private var brandBar: some View {
        HStack {
            Text("Habit\(Text("Grid").foregroundStyle(Theme.accent))")
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.4)
            Spacer()
            Menu {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                }
            } label: {
                Image(systemName: appearance.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).strokeBorder(Theme.border))
            }
            .accessibilityLabel("Appearance")
        }
        .padding(.top, 8)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Start by creating a habit").font(.headline)
            Text("Pick how often you want to do it, then tap any day to check in.")
                .font(.subheadline)
                .foregroundStyle(Theme.textMuted)
            Button("New Habit") { showingNewHabit = true }
                .buttonStyle(PanelButtonStyle(primary: true))
                .padding(.top, 4)
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusLg))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.border))
    }

    private var monthHeader: some View {
        HStack(spacing: 8) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.system(size: 24, weight: .semibold))
                .contentTransition(.numericText())
            Spacer()
            if !cal.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("Today") { withAnimation { month = cal.startOfMonth(for: .now) } }
                    .font(.subheadline.weight(.semibold))
                    .padding(.trailing, 4)
            }
            navButton("chevron.left", label: "Previous month") { shiftMonth(-1) }
            navButton("chevron.right", label: "Next month") { shiftMonth(1) }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(cal.orderedWeekdays, id: \.self) { weekday in
                Text(cal.shortWeekdaySymbols[weekday - 1].uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 6)
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Text("0")
            Capsule().fill(Theme.legendGradient).frame(width: 110, height: 10)
            Text("All done")
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.surface)
                .strokeBorder(Theme.border)
                .frame(width: 12, height: 12)
                .padding(.leading, 8)
            Text("Not logged")
        }
        .font(.footnote)
        .foregroundStyle(Theme.textMuted)
    }

    // MARK: - Cells

    /// Leading blanks for the first week, then one date per day of the month.
    private var cells: [Date?] {
        let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        return Array(repeating: nil, count: lead)
            + (0..<count).map { cal.date(byAdding: .day, value: $0, to: month) }
    }

    /// Archived habits still count toward past days, but don't make the app "set up".
    private var activeHabits: [Habit] { habits.filter { !$0.isArchived } }

    private func dayButton(_ date: Date, schedules: [HabitSchedule]) -> some View {
        let isFuture = date > cal.startOfDay(for: .now) && !cal.isDateInToday(date)
        return Button {
            selectedDay = SelectedDay(date: date)
        } label: {
            DayCell(
                date: date,
                summary: DaySummary(day: date, schedules: schedules),
                isToday: cal.isDateInToday(date),
                isSelected: selectedDay.map { cal.isDate($0.date, inSameDayAs: date) } ?? false,
                isFuture: isFuture
            )
        }
        .buttonStyle(PressableStyle())
        .disabled(isFuture || habits.isEmpty)
    }

    private func navButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).strokeBorder(Theme.border))
        }
        .accessibilityLabel(label)
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { value in
            let dx = value.translation.width
            guard abs(dx) > abs(value.translation.height), abs(dx) > 50 else { return }
            shiftMonth(dx < 0 ? 1 : -1)
        }
    }

    private func shiftMonth(_ delta: Int) {
        withAnimation(.snappy) {
            month = cal.date(byAdding: .month, value: delta, to: month) ?? month
        }
    }
}

struct SelectedDay: Identifiable {
    let date: Date
    var id: Date { date }
}

struct DayCell: View {
    let date: Date
    let summary: DaySummary
    let isToday: Bool
    let isSelected: Bool
    let isFuture: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let fraction = summary.fraction
        VStack(alignment: .leading, spacing: 0) {
            Text(date, format: .dateTime.day())
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isToday ? Color.white : Theme.text)
                .frame(width: 24, height: 24)
                .background { if isToday { Circle().fill(Theme.accent) } }
            Spacer(minLength: 2)
            Text(fraction == nil ? " " : "\(summary.done)/\(summary.due)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textMuted)
                .padding(.leading, 3)
        }
        .padding(5)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        .background(
            fraction.map { Theme.scaleFill($0, scheme) } ?? Theme.surface,
            in: RoundedRectangle(cornerRadius: Theme.radiusMd)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusMd)
                .strokeBorder(fraction.map { Theme.scaleBorder($0, scheme) } ?? Theme.border)
        )
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.radiusMd + 2)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .padding(-3)
            }
        }
        .opacity(isFuture ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let day = date.formatted(date: .complete, time: .omitted)
        guard summary.fraction != nil else { return "\(day), not logged" }
        return "\(day), \(summary.done) of \(summary.due) habits done"
    }
}

#Preview {
    CalendarView()
        .modelContainer(SampleData.container)
}
