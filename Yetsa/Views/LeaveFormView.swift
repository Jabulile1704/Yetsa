import SwiftUI
import SwiftData

/// Two dates. Everything that would have treated those days as work goes
/// quiet, and comes back by itself afterwards.
struct LeaveFormView: View {
    let editing: LeavePeriod?

    @Query private var schedules: [DaySchedule]
    @Query private var leaves: [LeavePeriod]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var first: Date
    @State private var last: Date

    private var calendar: Calendar { Clock.calendar }

    init(editing: LeavePeriod?) {
        self.editing = editing
        let calendar = Clock.calendar
        let today = calendar.startOfDay(for: .now)
        _first = State(initialValue: editing.map { Clock.date(dayKey: $0.firstDay, calendar: calendar) } ?? today)
        _last = State(initialValue: editing.map { Clock.date(dayKey: $0.lastDay, calendar: calendar) } ?? today)
    }

    private var draft: LeavePeriod {
        LeavePeriod(
            firstDay: Clock.dayKey(first, calendar: calendar),
            lastDay: Clock.dayKey(last, calendar: calendar)
        )
    }

    private var footer: String {
        let others = leaves.filter { $0 !== editing }
        let back = LeaveCalendar(others + [draft]).backAtWork(after: last, schedules: schedules)
        let quiet = "No work alarms or reminders on these days."
        guard let back else { return quiet }
        return "\(quiet) They start again on \(back.formatted(.dateTime.weekday(.wide).day().month(.wide)))."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("First day", selection: $first, displayedComponents: .date)
                    DatePicker("Last day", selection: $last, in: first..., displayedComponents: .date)
                } footer: {
                    Text(footer)
                }

                if let editing {
                    Button("Remove this leave", role: .destructive) {
                        modelContext.delete(editing)
                        finish()
                    }
                }
            }
            .navigationTitle(editing == nil ? "Add leave" : "Leave")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: first) { _, new in
                if last < new { last = new }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
    }

    private func save() {
        let wanted = draft
        if let editing {
            editing.firstDay = wanted.firstDay
            editing.lastDay = wanted.lastDay
        } else {
            modelContext.insert(wanted)
        }
        finish()
    }

    private func finish() {
        try? modelContext.save()
        Task { @MainActor in await AlertSync.refresh() }
        dismiss()
    }
}
