import Foundation
import UserNotifications
import XCTest
@testable import Yetsa

@MainActor
final class LeaveTests: XCTestCase {
    // Monday 4 to Friday 8 January 2027.
    private let leave = LeavePeriod(firstDay: 20270104, lastDay: 20270108)

    private var schedules: [DaySchedule] {
        (1...7).map { (2...6).contains($0) ? workdaySchedule(weekday: $0) : DaySchedule(weekday: $0, isWorkday: false) }
    }

    private func leaveCalendar(_ periods: [LeavePeriod]? = nil) -> LeaveCalendar {
        LeaveCalendar(periods ?? [leave], calendar: testCalendar, holidays: false)
    }

    private func plan(_ date: Date, tasks: [TaskItem] = []) -> DayPlan {
        PlanBuilder.plan(for: date, schedules: schedules, tasks: tasks, leaves: [leave], calendar: testCalendar)
    }

    func testBothEndsOfLeaveCount() {
        let calendar = leaveCalendar()
        XCTAssertFalse(calendar.isOnLeave(day(2027, 1, 3)))
        XCTAssertTrue(calendar.isOnLeave(day(2027, 1, 4)))
        XCTAssertTrue(calendar.isOnLeave(day(2027, 1, 8)))
        XCTAssertFalse(calendar.isOnLeave(day(2027, 1, 9)))
    }

    func testALeaveDayIsPlannedAsADayOff() {
        XCTAssertFalse(plan(day(2027, 1, 5)).isWorkday)
        XCTAssertNil(plan(day(2027, 1, 5)).departure)
        XCTAssertTrue(plan(day(2027, 1, 11)).isWorkday)
    }

    func testWorkRoutinesWaitButHomeOnesStay() {
        let iron = TaskItem(title: "Iron", recurrence: .weekdays)
        let desk = TaskItem(title: "Marking", context: .work, recurrence: .daily)
        let dishes = TaskItem(title: "Dishes", recurrence: .daily)
        let titles = plan(day(2027, 1, 5), tasks: [iron, desk, dishes]).windows.flatMap(\.tasks).map(\.title)
        XCTAssertEqual(titles, ["Dishes"])
    }

    func testBackAtWorkSkipsTheWeekend() {
        let back = leaveCalendar().backAtWork(after: day(2027, 1, 8), schedules: schedules)
        XCTAssertEqual(back, day(2027, 1, 11))
    }

    func testWeeklyRulesStandUntilLeaveIsClose() {
        XCTAssertNil(leaveCalendar().datedDays(from: day(2026, 12, 20)))
        XCTAssertNotNil(leaveCalendar().datedDays(from: day(2026, 12, 28)))
        XCTAssertNotNil(leaveCalendar().datedDays(from: day(2027, 1, 8)))
        XCTAssertNil(leaveCalendar().datedDays(from: day(2027, 1, 9)))
    }

    func testDatedDaysReachPastTheReturn() {
        let days = leaveCalendar().datedDays(from: day(2027, 1, 5))
        XCTAssertEqual(days?.first, day(2027, 1, 5))
        XCTAssertEqual(days?.last, day(2027, 1, 22))
    }

    func testASecondLeaveSoonAfterExtendsTheStretch() {
        let second = LeavePeriod(firstDay: 20270118, lastDay: 20270119)
        let days = leaveCalendar([leave, second]).datedDays(from: day(2027, 1, 5))
        XCTAssertEqual(days?.last, day(2027, 2, 2))
    }

    func testRemindersAreSilentOnLeaveAndReturnAfter() throws {
        let calendar = leaveCalendar()
        let now = day(2027, 1, 3)
        let days = try XCTUnwrap(calendar.datedDays(from: now))
        let ids = NotificationScheduler.datedRequests(days, schedules: schedules, leave: calendar, now: now)
            .map(\.identifier)

        for key in 20270104...20270108 {
            XCTAssertFalse(ids.contains { $0.hasSuffix("\(key)") }, "\(key) should be silent: \(ids)")
        }
        XCTAssertFalse(ids.contains("eveningPrep-20270103"), "nothing to get ready for before leave")
        XCTAssertTrue(ids.contains("eveningPrep-20270110"))
        XCTAssertTrue(ids.contains("leavingSoon-20270111"))
        XCTAssertLessThanOrEqual(ids.count, 45)
    }

    func testTheLastEveningOfLeaveSaysToGetReadyWhenWorkIsNext() {
        let midweek = leaveCalendar([LeavePeriod(firstDay: 20270104, lastDay: 20270105)])
        XCTAssertTrue(midweek.allows(.eveningPrep, on: day(2027, 1, 5), schedules: schedules))
        XCTAssertFalse(midweek.allows(.eveningPrep, on: day(2027, 1, 4), schedules: schedules))
        XCTAssertFalse(midweek.allows(.morningDigest, on: day(2027, 1, 5), schedules: schedules))
    }

    func testTheMorningRunFindsTheFirstMorningBackFromALongLeave() {
        let now = Date.now
        let calendar = Clock.calendar
        let end = calendar.date(byAdding: .day, value: 30, to: now) ?? now
        let long = LeavePeriod(
            firstDay: Clock.dayKey(now, calendar: calendar),
            lastDay: Clock.dayKey(end, calendar: calendar)
        )
        let shower = TaskItem(title: "Shower", preferredWindow: .morning, recurrence: .weekdays)
        shower.isMorningRun = true
        let run = MorningRun.upcoming(from: now, schedules: schedules, tasks: [shower], leaves: [long])
        XCTAssertGreaterThan(run?.departure ?? .distantPast, end)
    }
}
