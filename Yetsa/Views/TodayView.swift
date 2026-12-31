import SwiftUI
import SwiftData

/// The day dealt one card at a time. Right is done, left is later, and the
/// whole day is a tap away for when one card is not enough.
struct TodayView: View {
    private enum Move {
        case settled(TaskItem)
        case later(ObjectIdentifier)
        case oneMore(TaskItem)
    }

    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query private var schedules: [DaySchedule]
    @Query private var leaves: [LeavePeriod]
    @AppStorage(PublicHoliday.defaultsKey) private var takesHolidays = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var now = Date.now
    @State private var later: [ObjectIdentifier] = []
    @State private var moves: [Move] = []
    @State private var running: RunningTask?
    @State private var drag: CGFloat = 0
    @State private var isLeaving = false
    @State private var doneCount = 0
    @State private var laterCount = 0

    @State private var editing: TaskItem?
    @State private var isAdding = false
    @State private var showingRun = false
    @State private var showingDay = false

    private var calendar: Calendar { Clock.calendar }

    private var plan: DayPlan {
        PlanBuilder.plan(for: now, schedules: schedules, tasks: tasks, leaves: leaves)
    }

    var body: some View {
        let plan = plan
        let cards = DayDeck(plan: plan, now: now, later: later).cards

        VStack(spacing: 0) {
            header(plan)
            windowLine(plan)
                .padding(.top, 18)
            deck(cards)
                .padding(.top, 12)
            controls(isEmpty: cards.isEmpty)
                .padding(.top, 18)
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 20)
        .background(Color(.systemGroupedBackground))
        .sheet(item: $editing) { TaskFormView(editing: $0) }
        .sheet(isPresented: $isAdding) { TaskFormView(editing: nil) }
        .sheet(isPresented: $showingRun) { MorningRunView() }
        .sheet(isPresented: $showingDay) { DayListView().presentationDragIndicator(.visible) }
        .sensoryFeedback(.success, trigger: doneCount)
        .sensoryFeedback(.impact(weight: .light), trigger: laterCount)
        .onChange(of: calendar.startOfDay(for: now)) { _, _ in
            later = []
            moves = []
            running = nil
        }
        .task {
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    // MARK: - Top

    private func header(_ plan: DayPlan) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Today")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(plan.subtitle(
                    leave: LeaveCalendar(leaves, holidays: takesHolidays), schedules: schedules, now: now
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    glassIcon("sunrise", label: "Morning run") { showingRun = true }
                    glassIcon("plus", label: "Add a task") { isAdding = true }
                }
            }
        }
        .padding(.top, 8)
    }

    private func glassIcon(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
    }

    /// Where you are in the day, and the way through to all of it.
    private func windowLine(_ plan: DayPlan) -> some View {
        let window = plan.currentWindow(now)
        return Button { showingDay = true } label: {
            HStack(spacing: 6) {
                Text(window?.kind.label ?? "Whole day")
                    .font(.title3.weight(.semibold))
                Spacer()
                if let window {
                    Text(freeText(window))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(window.spareMinutes(from: now) < 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the whole day")
    }

    private func freeText(_ window: DayWindow) -> String {
        let spare = window.spareMinutes(from: now)
        return spare < 0 ? "\(Clock.durationString(-spare)) over" : "\(Clock.durationString(spare)) free"
    }

    // MARK: - Deck

    private func deck(_ cards: [DayDeck.Card]) -> some View {
        ZStack {
            if cards.isEmpty {
                ContentUnavailableView(
                    "The rest is yours", systemImage: "checkmark", description: Text("Nothing left on today's list.")
                )
            }
            ForEach(Array(cards.prefix(3).enumerated()), id: \.element.id) { index, card in
                let lift = min(1, abs(drag) / 160)
                let depth = max(0, CGFloat(index) - (index > 0 ? lift : 0))

                DeckCard(
                    card: card,
                    running: running?.id == card.id ? running : nil,
                    pull: index == 0 ? max(-1, min(1, drag / 100)) : 0,
                    onStart: { toggleTimer(card) },
                    onOneMore: { oneMore(card) }
                )
                .shadow(color: .black.opacity(index == 0 ? 0.10 : 0.05), radius: 16, y: 8)
                .scaleEffect(1 - depth * 0.055, anchor: .bottom)
                .offset(x: index == 0 ? drag : 0, y: depth * 16)
                .rotationEffect(.degrees(index == 0 && !reduceMotion ? drag / 26 : 0), anchor: .bottom)
                .zIndex(Double(-index))
                .allowsHitTesting(index == 0 && !isLeaving)
                .accessibilityHidden(index > 0)
                .onTapGesture { editing = card.task }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { editing = card.task }
                    Button("Skip today", systemImage: "arrow.uturn.forward") { skip(card) }
                }
                .accessibilityAction(named: "Edit") { editing = card.task }
                .accessibilityAction(named: "Skip today") { skip(card) }
                .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 32)
        .gesture(swipe(cards.first))
    }

    private func swipe(_ top: DayDeck.Card?) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard top != nil, !isLeaving else { return }
                drag = value.translation.width
            }
            .onEnded { value in
                guard let top, !isLeaving else { return }
                let reach = value.predictedEndTranslation.width
                if abs(drag) > 100 || (abs(reach) > 260 && reach * drag > 0) {
                    leave(top, isDone: drag > 0)
                } else {
                    withAnimation(.snappy) { drag = 0 }
                }
            }
    }

    private func controls(isEmpty: Bool) -> some View {
        let top = DayDeck(plan: plan, now: now, later: later).cards.first
        return GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { if let top { leave(top, isDone: false) } } label: {
                    Text("Later").frame(maxWidth: .infinity, minHeight: 52).contentShape(.capsule)
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(isEmpty)
                .opacity(isEmpty ? 0.4 : 1)

                Button(action: undo) {
                    Image(systemName: "arrow.uturn.backward").frame(width: 52, height: 52).contentShape(.circle)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .disabled(moves.isEmpty)
                .opacity(moves.isEmpty ? 0.4 : 1)
                .accessibilityLabel("Undo")

                Button { if let top { leave(top, isDone: true) } } label: {
                    Label("Done", systemImage: "checkmark")
                        .frame(maxWidth: .infinity, minHeight: 52).contentShape(.capsule)
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(isEmpty)
                .opacity(isEmpty ? 0.4 : 1)
            }
            .font(.headline)
            .buttonStyle(.plain)
        }
    }

    // MARK: - Moves

    private func leave(_ card: DayDeck.Card, isDone: Bool) {
        guard !isLeaving else { return }
        isLeaving = true
        withAnimation(.easeOut(duration: 0.24)) {
            drag = isDone ? 520 : -520
        } completion: {
            // The next card is already sitting where the old one was, so the
            // swap itself must not animate.
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                if isDone { finish(card) } else { putBack(card) }
                drag = 0
                isLeaving = false
            }
        }
    }

    private func day(for task: TaskItem) -> Date { task.recurrence == .once ? .now : plan.date }

    private func finish(_ card: DayDeck.Card) {
        // A timed task records what it really took, which is what corrects the
        // estimate later on.
        let minutes = running?.id == card.id ? (running?.seconds(at: .now) ?? 0) / 60 : 0
        RecurrenceEngine.toggle(card.task, on: day(for: card.task), calendar: calendar, minutesTaken: minutes)
        if running?.id == card.id { running = nil }
        moves.append(.settled(card.task))
        doneCount += 1
    }

    private func putBack(_ card: DayDeck.Card) {
        if running?.id == card.id { running = nil }
        later.removeAll { $0 == card.id }
        later.append(card.id)
        moves.append(.later(card.id))
        laterCount += 1
    }

    private func skip(_ card: DayDeck.Card) {
        if running?.id == card.id { running = nil }
        withAnimation(.snappy) {
            RecurrenceEngine.skip(card.task, on: day(for: card.task), calendar: calendar)
        }
        moves.append(.settled(card.task))
    }

    private func oneMore(_ card: DayDeck.Card) {
        let task = card.task
        withAnimation(.snappy) { task.batchDone = min(task.batchTotal, task.batchDone + 1) }
        moves.append(.oneMore(task))
        if task.batchDone >= task.batchTotal {
            leave(card, isDone: true)
        } else {
            laterCount += 1
        }
    }

    private func undo() {
        guard !isLeaving, let last = moves.popLast() else { return }
        withAnimation(.snappy) {
            switch last {
            case .settled(let task):
                // It may already have been unticked from the whole-day list.
                if RecurrenceEngine.isSettled(task, on: plan.date, calendar: calendar) {
                    RecurrenceEngine.toggle(task, on: day(for: task), calendar: calendar)
                }
                later.removeAll { $0 == ObjectIdentifier(task) }
            case .later(let id):
                later.removeAll { $0 == id }
            case .oneMore(let task):
                task.batchDone = max(0, task.batchDone - 1)
            }
        }
    }

    private func toggleTimer(_ card: DayDeck.Card) {
        withAnimation(.snappy) {
            running = running?.id == card.id ? nil : RunningTask(id: card.id, since: .now)
        }
    }
}
