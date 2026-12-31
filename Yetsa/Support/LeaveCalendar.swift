import Foundation

/// Answers "am I at work that day?" once leave is taken into account, and
/// works out which days need alerts of their own.
///
/// Weekly alarms and notifications repeat forever and cannot skip a date. So
/// while leave is close or under way the weekly rules are swapped for alerts
/// on individual days, which reach past the end of leave: the first morning
/// back has to ring even if the app was never opened in between.
struct LeaveCalendar {
    /// How close leave has to be before the weekly rules are swapped out.
    static let leadDays = 7
    /// How far past the end of leave alerts are laid down.
    static let returnDays = 14

    let periods: [LeavePeriod]
    let calendar: Calendar

    init(_ periods: [LeavePeriod], calendar: Calendar = Clock.calendar) {
        self.periods = periods
        self.calendar = calendar
    }

    func isOnLeave(_ date: Date) -> Bool {
        let key = Clock.dayKey(date, calendar: calendar)
        return periods.contains { $0.firstDay <= key && key <= $0.lastDay }
    }

    /// Leave that has not finished yet, soonest first.
    func unfinished(from now: Date) -> [LeavePeriod] {
        let today = Clock.dayKey(now, calendar: calendar)
        return periods.filter { $0.lastDay >= today }.sorted { $0.firstDay < $1.firstDay }
    }

    /// The first working day after `date` that is not leave.
    func backAtWork(after date: Date, schedules: [DaySchedule]) -> Date? {
        for offset in 1...400 {
            guard let day = adding(offset, to: date) else { continue }
            if isWorking(day, schedules: schedules) { return day }
        }
        return nil
    }

    func isWorking(_ day: Date, schedules: [DaySchedule]) -> Bool {
        PlanBuilder.schedule(for: day, in: schedules, leaves: periods, calendar: calendar).isWorkday
    }

    /// The days that need alerts of their own, or `nil` when no leave is near
    /// and the weekly rules can stand. Leave days are included; what is
    /// allowed on each is `allows`.
    func datedDays(from now: Date) -> [Date]? {
        let today = calendar.startOfDay(for: now)
        guard let lead = adding(Self.leadDays, to: today) else { return nil }

        var reach = Clock.dayKey(lead, calendar: calendar)
        var last: Int?
        // A second leave starting soon after the first extends the stretch.
        for period in unfinished(from: now) where period.firstDay <= reach {
            last = max(last ?? 0, period.lastDay)
            let end = Clock.date(dayKey: period.lastDay, calendar: calendar)
            guard let horizon = adding(Self.returnDays, to: end) else { continue }
            reach = max(reach, Clock.dayKey(horizon, calendar: calendar))
        }
        guard last != nil else { return nil }

        let count = calendar.dateComponents(
            [.day], from: today, to: Clock.date(dayKey: reach, calendar: calendar)
        ).day ?? 0
        return (0...max(0, count)).compactMap { adding($0, to: today) }
    }

    /// Whether a reminder belongs on a day. Leave is silent, with one
    /// exception: the evening before going back still says to get ready.
    func allows(_ kind: NotificationKind, on day: Date, schedules: [DaySchedule]) -> Bool {
        let tomorrow = adding(1, to: day) ?? day
        if isOnLeave(day) {
            return kind == .eveningPrep && isWorking(tomorrow, schedules: schedules)
        }
        return !(kind == .eveningPrep && isOnLeave(tomorrow))
    }

    /// When to ask for the app to be opened, because alerts depend on it:
    /// shortly before leave that is still far off, or a week after leave ends
    /// if nobody has looked since. Opening the app replaces this.
    func nudgeDay(from now: Date) -> Date? {
        if let days = datedDays(from: now) {
            return days.last.flatMap { adding(-Self.returnDays / 2, to: $0) }
        }
        return unfinished(from: now).first.flatMap {
            adding(-2, to: Clock.date(dayKey: $0.firstDay, calendar: calendar))
        }
    }

    private func adding(_ days: Int, to date: Date) -> Date? {
        calendar.date(byAdding: .day, value: days, to: date)
    }
}
