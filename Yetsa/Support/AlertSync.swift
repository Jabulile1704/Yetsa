import Foundation
import AlarmKit
import SwiftData

/// The one way alarms and reminders get laid down. It reads the week and the
/// leave itself, so no caller can forget to pass the leave along.
@MainActor
enum AlertSync {
    private static let signatureKey = "alerts.signature"
    private static var last: Task<Int, Never>?

    /// Returns how many alarms are scheduled.
    ///
    /// Unforced, this does its work once a day, or when leave, permission or
    /// timezone has changed. It then leaves a ringing or snoozing alarm alone:
    /// opening the app at 05:50 must not cancel the snooze.
    @discardableResult
    static func refresh(force: Bool = true) async -> Int {
        // One at a time. Two interleaved runs would each clear, then each add,
        // leaving every alarm doubled.
        let previous = last
        let task = Task { @MainActor in
            _ = await previous?.value
            return await run(force: force)
        }
        last = task
        return await task.value
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: signatureKey)
    }

    private static func run(force: Bool) async -> Int {
        let leaves = YetsaStore.fetch(LeavePeriod.self)
        let signature = await signature(leaves)
        if !force {
            guard signature != UserDefaults.standard.string(forKey: signatureKey),
                  !AlarmScheduler.isAnySounding else { return AlarmScheduler.scheduledCount }
        }

        let schedules = YetsaStore.fetch(DaySchedule.self)
        let calendar = LeaveCalendar(leaves)
        await NotificationScheduler.reschedule(schedules: schedules, leave: calendar)
        let count = await AlarmScheduler.reschedule(schedules: schedules, leave: calendar)
        UserDefaults.standard.set(signature, forKey: signatureKey)
        return count
    }

    private static func signature(_ leaves: [LeavePeriod]) async -> String {
        let calendar = Clock.calendar
        let days = leaves.map { "\($0.firstDay)-\($0.lastDay)" }.sorted().joined(separator: ",")
        let reminders = await NotificationScheduler.authorizationStatus().rawValue
        return [
            "\(Clock.dayKey(.now, calendar: calendar))", days, calendar.timeZone.identifier,
            "\(PublicHoliday.isEnabled)",
            "\(reminders)", "\(AlarmScheduler.authorizationState)"
        ].joined(separator: "|")
    }
}
