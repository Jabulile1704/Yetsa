import Foundation

/// Finds the right scaffold for a date and hands back a built plan. Views call
/// this rather than touching `DayPlanner` directly, so a missing schedule can
/// never crash a screen.
enum PlanBuilder {

    /// Leave or a public holiday borrows the shape of a day off, so it gets the lie-in and
    /// the open afternoon as well as losing the commute.
    static func schedule(
        for date: Date,
        in schedules: [DaySchedule],
        leaves: [LeavePeriod],
        calendar: Calendar
    ) -> DaySchedule {
        let weekday = calendar.component(.weekday, from: date)
        if LeaveCalendar(leaves, calendar: calendar).isOff(date) {
            let dayOff = [weekday, 7, 1].lazy
                .compactMap { day in schedules.first { $0.weekday == day && !$0.isWorkday } }
                .first
            return dayOff ?? DaySchedule(weekday: weekday, isWorkday: false)
        }
        if let match = schedules.first(where: { $0.weekday == weekday }) { return match }
        return DaySchedule(weekday: weekday, isWorkday: (2...6).contains(weekday))
    }

    static func plan(
        for date: Date,
        schedules: [DaySchedule],
        tasks: [TaskItem],
        leaves: [LeavePeriod],
        calendar: Calendar = Clock.calendar
    ) -> DayPlan {
        let schedule = schedule(for: date, in: schedules, leaves: leaves, calendar: calendar)
        // Working-day routines and anything done at a desk wait for the return.
        let isOff = LeaveCalendar(leaves, calendar: calendar).isOff(date)
        let relevant = isOff
            ? tasks.filter { $0.recurrence != .weekdays && $0.context != .work }
            : tasks
        return DayPlanner.plan(for: date, schedule: schedule, tasks: relevant, calendar: calendar)
    }
}
