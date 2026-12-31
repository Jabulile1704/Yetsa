import Foundation
import XCTest
@testable import Yetsa

@MainActor
final class PublicHolidayTests: XCTestCase {
    private var schedules: [DaySchedule] {
        (1...7).map { (2...6).contains($0) ? workdaySchedule(weekday: $0) : DaySchedule(weekday: $0, isWorkday: false) }
    }

    private func off(_ leaves: [LeavePeriod] = [], holidays: Bool = true) -> LeaveCalendar {
        LeaveCalendar(leaves, calendar: testCalendar, holidays: holidays)
    }

    /// Human Rights Day and the Day of Goodwill both land on a Sunday in 2027.
    func testTheWholeOf2027() {
        XCTAssertEqual(PublicHoliday.all(in: 2027).map(\.dayKey), [
            20270101, 20270321, 20270322, 20270326, 20270329, 20270427, 20270501,
            20270616, 20270809, 20270924, 20271216, 20271225, 20271226, 20271227
        ])
    }

    func testEasterMovesCorrectly() {
        let goodFridays = [2024: 20240329, 2025: 20250418, 2026: 20260403, 2028: 20280414, 2030: 20300419]
        for (year, key) in goodFridays {
            XCTAssertEqual(PublicHoliday.on(key)?.name, "Good Friday", "\(year)")
        }
    }

    func testAMondayThatIsAlreadyAHolidayIsNotCountedTwice() {
        // Christmas Day 2033 is a Sunday; the Monday is the Day of Goodwill.
        XCTAssertEqual(PublicHoliday.on(20331226)?.name, "Day of Goodwill")
        XCTAssertNil(PublicHoliday.on(20331227))
    }

    func testAHolidayIsPlannedAsADayOffAndCanBeSwitchedOff() {
        XCTAssertFalse(off().isWorking(day(2027, 6, 16), schedules: schedules))
        XCTAssertTrue(off(holidays: false).isWorking(day(2027, 6, 16), schedules: schedules))
        let plan = PlanBuilder.plan(
            for: day(2027, 6, 16), schedules: schedules, tasks: [], leaves: [], calendar: testCalendar
        )
        XCTAssertFalse(plan.isWorkday)
    }

    func testRemindersSkipTheHolidayAndNothingElse() throws {
        let now = day(2027, 6, 14)
        let days = try XCTUnwrap(off().datedDays(from: now))
        let ids = NotificationScheduler.datedRequests(days, schedules: schedules, leave: off(), now: now)
            .map(\.identifier)
        XCTAssertTrue(ids.contains("leavingSoon-20270615"))
        XCTAssertFalse(ids.contains("eveningPrep-20270615"))
        XCTAssertFalse(ids.contains("leavingSoon-20270616"))
        XCTAssertFalse(ids.contains("morningDigest-20270616"))
        XCTAssertTrue(ids.contains("eveningPrep-20270616"))
        XCTAssertTrue(ids.contains("leavingSoon-20270617"))
    }

    func testDatedStretchForAHolidayStaysShort() {
        XCTAssertNil(off().datedDays(from: day(2027, 7, 1)))
        // Reconciliation Day, then Christmas inside the fortnight after it.
        XCTAssertEqual(off().datedDays(from: day(2027, 12, 10))?.last, day(2027, 12, 30))
        XCTAssertEqual(off().nudgeDay(from: day(2027, 7, 1)), day(2027, 8, 7))
    }

    func testLeaveEndingAgainstAHolidayGoesBackAfterIt() {
        let leave = LeavePeriod(firstDay: 20270322, lastDay: 20270325)
        XCTAssertEqual(off([leave]).backAtWork(after: day(2027, 3, 25), schedules: schedules), day(2027, 3, 30))
    }
}
