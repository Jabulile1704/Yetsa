import Foundation
import SwiftData

/// A stretch of days off work, both ends included.
///
/// Days are stored as plain numbers — 20261231 — rather than as instants.
/// Leave is exactly when people change timezone, and a stored midnight would
/// slide onto the neighbouring day when they do.
@Model
final class LeavePeriod {
    var firstDay: Int = 0
    var lastDay: Int = 0
    /// Where home was when this was entered. Alarms for the return are laid
    /// down ahead of time and have to ring at home's 05:45, not the beach's.
    var timeZoneID: String = TimeZone.current.identifier

    init(firstDay: Int, lastDay: Int) {
        self.firstDay = firstDay
        self.lastDay = max(firstDay, lastDay)
    }
}

extension Clock {
    nonisolated static func dayKey(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    nonisolated static func date(dayKey: Int, calendar: Calendar) -> Date {
        let parts = DateComponents(year: dayKey / 10_000, month: dayKey / 100 % 100, day: dayKey % 100)
        return calendar.date(from: parts) ?? .now
    }
}
