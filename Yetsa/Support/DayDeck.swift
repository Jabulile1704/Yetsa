import Foundation

/// The order tasks are dealt in: what belongs to now, then what is still
/// coming, then anything left behind by a window that has gone.
struct DayDeck {
    struct Card: Identifiable {
        let task: TaskItem
        let window: DayWindow
        let place: String

        var id: ObjectIdentifier { ObjectIdentifier(task) }
    }

    let cards: [Card]

    /// `later` holds tasks put to the back, oldest first.
    init(plan: DayPlan, now: Date, later: [ObjectIdentifier] = [], calendar: Calendar = Clock.calendar) {
        func rank(_ window: DayWindow) -> Int {
            if window.isCurrent(now) { return 0 }
            return window.isPast(now) ? 2 : 1
        }
        let dealt = plan.windows
            .sorted { (rank($0), $0.start) < (rank($1), $1.start) }
            .flatMap { window in
                window.tasks
                    .filter { !RecurrenceEngine.isSettled($0, on: plan.date, calendar: calendar) }
                    .map { task in
                        let place = switch rank(window) {
                        case 0: "Now"
                        case 1: "\(window.kind.label), \(Clock.clockString(window.start))"
                        default: "Left from \(window.kind.label.lowercased())"
                        }
                        return Card(task: task, window: window, place: place)
                    }
            }
        cards = dealt.filter { !later.contains($0.id) }
            + later.compactMap { id in dealt.first { $0.id == id } }
    }
}

extension DayPlan {
    func subtitle(leave: LeaveCalendar, schedules: [DaySchedule], now: Date) -> String {
        if leave.isOnLeave(now) {
            let back = leave.backAtWork(after: now, schedules: schedules)
                .map { " · back \($0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))" }
            return "On leave" + (back ?? "")
        }

        let day = date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
        if let holiday = leave.holiday(on: now) { return "\(day) · \(holiday.name)" }
        let all = windows.flatMap(\.tasks)
        guard !all.isEmpty else { return day }
        let done = all.filter { RecurrenceEngine.isSettled($0, on: date, calendar: Clock.calendar) }.count
        return "\(day) · \(done) of \(all.count) done"
    }
}
