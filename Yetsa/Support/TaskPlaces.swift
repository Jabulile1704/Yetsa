import Foundation

/// One-off tasks sorted by where they can be done.
struct TaskPlaces {
    struct Place: Identifiable {
        let context: TaskContext
        /// What the opened tile lists: open tasks, then anything finished today
        /// so a mis-tap can be taken back.
        let tasks: [TaskItem]
        let open: [TaskItem]
        let isHere: Bool

        var id: TaskContext { context }
        var minutes: Int { open.reduce(0) { $0 + max(0, $1.estimateMinutes) } }
    }

    let places: [Place]
    var open: [TaskItem] { places.flatMap(\.open) }

    init(
        tasks: [TaskItem],
        window: WindowKind?,
        showingDone: Bool = false,
        now: Date = .now,
        calendar: Calendar = Clock.calendar
    ) {
        let oneOffs = tasks.filter { $0.recurrence == .once && !$0.isArchived }
        let here = window?.place
        places = TaskContext.allCases.compactMap { context in
            let mine = oneOffs.filter { $0.context == context }
            let open = mine.filter(\.completions.isEmpty).sorted(by: Self.isSooner)
            let done = mine.filter { task in
                guard let settled = task.completions.first else { return false }
                return showingDone || calendar.isDate(settled.forDay, inSameDayAs: now)
            }
            // Lunch is a narrow case, so it only takes up room when it is used.
            if context == .lunch, open.isEmpty, done.isEmpty { return nil }
            return Place(context: context, tasks: open + done, open: open, isHere: context == here)
        }
    }

    static func isSooner(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        switch (lhs.dueDate, rhs.dueDate) {
        case (let a?, let b?): a == b ? lhs.createdAt < rhs.createdAt : a < b
        case (nil, _?): false
        case (_?, nil): true
        default: lhs.createdAt < rhs.createdAt
        }
    }
}

extension WindowKind {
    /// Where the scaffold expects you to be. It is the timetable's answer, not
    /// a location fix.
    var place: TaskContext {
        switch self {
        case .morning, .evening, .afternoon: .home
        case .workMorning, .workAfternoon: .work
        case .commuteOut, .commuteHome: .errand
        case .lunch: .lunch
        }
    }
}
