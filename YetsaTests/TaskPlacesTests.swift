import Foundation
import XCTest
@testable import Yetsa

@MainActor
final class TaskPlacesTests: XCTestCase {
    private let today = day(2026, 10, 19)

    private func sorted(_ tasks: [TaskItem], window: WindowKind? = nil, showingDone: Bool = false) -> TaskPlaces {
        TaskPlaces(tasks: tasks, window: window, showingDone: showingDone, now: today, calendar: testCalendar)
    }

    private func place(_ context: TaskContext, in places: TaskPlaces) throws -> TaskPlaces.Place {
        try XCTUnwrap(places.places.first { $0.context == context })
    }

    func testEveryPlaceShowsExceptAnUnusedLunch() {
        XCTAssertEqual(sorted([]).places.map(\.context), [.home, .work, .errand, .phone, .anywhere])
        let lunch = TaskItem(title: "Bank", context: .lunch)
        XCTAssertTrue(sorted([lunch]).places.contains { $0.context == .lunch })
    }

    func testRoutinesStayOutAndTheSoonestComesFirst() throws {
        let later = TaskItem(title: "Later", estimateMinutes: 20, dueDate: day(2026, 10, 25))
        let undated = TaskItem(title: "Undated", estimateMinutes: 5)
        let sooner = TaskItem(title: "Sooner", estimateMinutes: 10, dueDate: day(2026, 10, 20))
        let routine = TaskItem(title: "Routine", recurrence: .daily)
        let home = try place(.home, in: sorted([later, undated, sooner, routine]))
        XCTAssertEqual(home.tasks.map(\.title), ["Sooner", "Later", "Undated"])
        XCTAssertEqual(home.minutes, 35)
    }

    func testFinishedTodayStaysToBeTakenBackButIsNotCounted() throws {
        let fresh = TaskItem(title: "Today")
        let old = TaskItem(title: "Last week")
        RecurrenceEngine.toggle(fresh, on: today, calendar: testCalendar)
        RecurrenceEngine.toggle(old, on: day(2026, 10, 12), calendar: testCalendar)

        let home = try place(.home, in: sorted([fresh, old]))
        XCTAssertEqual(home.tasks.map(\.title), ["Today"])
        XCTAssertTrue(home.open.isEmpty)
        XCTAssertEqual(try place(.home, in: sorted([fresh, old], showingDone: true)).tasks.count, 2)
    }

    func testTheTimetableDecidesWhichPlaceStandsOut() {
        XCTAssertEqual(sorted([], window: .workMorning).places.filter(\.isHere).map(\.context), [.work])
        XCTAssertEqual(sorted([], window: .evening).places.filter(\.isHere).map(\.context), [.home])
        XCTAssertTrue(sorted([]).places.allSatisfy { !$0.isHere })
    }
}
