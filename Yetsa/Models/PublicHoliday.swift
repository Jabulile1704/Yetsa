import Foundation

/// South Africa's public holidays, worked out from the Public Holidays Act
/// rather than listed, so no year ever runs out.
///
/// One-off holidays, such as an election day, are proclaimed as they come and
/// cannot be worked out. Those go in as leave.
struct PublicHoliday: Hashable, Sendable {
    /// yyyymmdd, like `LeavePeriod`.
    let dayKey: Int
    let name: String

    nonisolated static let defaultsKey = "holidays.southAfrica"

    /// On unless switched off in Setup.
    nonisolated static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: defaultsKey) == nil
            || UserDefaults.standard.bool(forKey: defaultsKey)
    }

    nonisolated static func on(_ dayKey: Int) -> PublicHoliday? {
        all(in: dayKey / 10_000).first { $0.dayKey == dayKey }
    }

    /// The next `count` holidays, today's included.
    nonisolated static func upcoming(from dayKey: Int, count: Int) -> [PublicHoliday] {
        let year = dayKey / 10_000
        return Array((all(in: year) + all(in: year + 1)).filter { $0.dayKey >= dayKey }.prefix(count))
    }

    nonisolated static func all(in year: Int) -> [PublicHoliday] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let easter = Clock.date(dayKey: easterSunday(year), calendar: calendar)
        func key(_ offset: Int, from date: Date) -> Int {
            Clock.dayKey(calendar.date(byAdding: .day, value: offset, to: date) ?? date, calendar: calendar)
        }

        let named = [
            (101, "New Year's Day"), (321, "Human Rights Day"), (427, "Freedom Day"),
            (501, "Workers' Day"), (616, "Youth Day"), (809, "National Women's Day"),
            (924, "Heritage Day"), (1216, "Day of Reconciliation"),
            (1225, "Christmas Day"), (1226, "Day of Goodwill")
        ].map { PublicHoliday(dayKey: year * 10_000 + $0.0, name: $0.1) } + [
            PublicHoliday(dayKey: key(-2, from: easter), name: "Good Friday"),
            PublicHoliday(dayKey: key(1, from: easter), name: "Family Day")
        ]

        // A holiday on a Sunday makes the Monday one too, unless it already is.
        let taken = Set(named.map(\.dayKey))
        let mondays = named.compactMap { holiday -> PublicHoliday? in
            let date = Clock.date(dayKey: holiday.dayKey, calendar: calendar)
            guard calendar.component(.weekday, from: date) == 1 else { return nil }
            let monday = key(1, from: date)
            return taken.contains(monday) ? nil : PublicHoliday(dayKey: monday, name: "\(holiday.name) (observed)")
        }
        return (named + mondays).sorted { $0.dayKey < $1.dayKey }
    }

    /// The anonymous Gregorian algorithm, as yyyymmdd.
    private nonisolated static func easterSunday(_ year: Int) -> Int {
        let golden = year % 19
        let century = year / 100
        let rest = year % 100
        let correction = (century - (century + 8) / 25 + 1) / 3
        let moon = (19 * golden + century - century / 4 - correction + 15) % 30
        let weekday = (32 + 2 * (century % 4) + 2 * (rest / 4) - moon - rest % 4) % 7
        let late = (golden + 11 * moon + 22 * weekday) / 451
        let sum = moon + weekday - 7 * late + 114
        return year * 10_000 + sum / 31 * 100 + sum % 31 + 1
    }
}
