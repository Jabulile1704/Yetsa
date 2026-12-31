import Foundation
import XCTest
@testable import Yetsa

@MainActor
final class DayDeckTests: XCTestCase {
    private let monday = day(2026, 10, 19)
    private let iron = TaskItem(title: "Iron", preferredWindow: .morning, recurrence: .weekdays)
    private let prep = TaskItem(title: "Prep", context: .work, preferredWindow: .workAfternoon, recurrence: .weekdays)
    private let cook = TaskItem(title: "Cook", preferredWindow: .evening, recurrence: .daily)

    private func deck(hour: Int, later: [TaskItem] = []) -> DayDeck {
        let plan = DayPlanner.plan(
            for: monday, schedule: workdaySchedule(weekday: 2), tasks: [iron, prep, cook], calendar: testCalendar
        )
        let now = testCalendar.date(byAdding: .hour, value: hour, to: monday) ?? monday
        return DayDeck(plan: plan, now: now, later: later.map { ObjectIdentifier($0) }, calendar: testCalendar)
    }

    func testNowComesFirstThenWhatIsComingThenWhatWasMissed() {
        XCTAssertEqual(deck(hour: 7).cards.map(\.task.title), ["Iron", "Prep", "Cook"])
        XCTAssertEqual(deck(hour: 14).cards.map(\.task.title), ["Prep", "Cook", "Iron"])
        XCTAssertEqual(deck(hour: 18).cards.map(\.task.title), ["Cook", "Iron", "Prep"])
    }

    func testLaterGoesToTheBackInTheOrderItWasPutThere() {
        XCTAssertEqual(deck(hour: 7, later: [iron]).cards.map(\.task.title), ["Prep", "Cook", "Iron"])
        XCTAssertEqual(deck(hour: 7, later: [prep, iron]).cards.map(\.task.title), ["Cook", "Prep", "Iron"])
    }

    func testSettledTasksLeaveTheDeckEvenIfPutOffFirst() {
        RecurrenceEngine.toggle(iron, on: monday, calendar: testCalendar)
        RecurrenceEngine.skip(prep, on: monday, calendar: testCalendar)
        XCTAssertEqual(deck(hour: 7, later: [iron]).cards.map(\.task.title), ["Cook"])
    }

    func testSpareTimeCountsDownOnceAWindowIsUnderWay() throws {
        let plan = DayPlanner.plan(
            for: monday, schedule: workdaySchedule(weekday: 2), tasks: [cook], calendar: testCalendar
        )
        let evening = try XCTUnwrap(plan.window(.evening))
        XCTAssertEqual(evening.spareMinutes(from: monday), evening.freeMinutes)
        let nearlyBed = evening.end.addingTimeInterval(-20 * 60)
        XCTAssertEqual(evening.spareMinutes(from: nearlyBed), 20 - cook.estimateMinutes)
    }
}
