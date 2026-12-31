import SwiftUI

/// A task that is being timed, and since when.
struct RunningTask: Equatable {
    let id: ObjectIdentifier
    let since: Date

    func seconds(at date: Date) -> Int { max(0, Int(date.timeIntervalSince(since))) }
}

/// One task, big enough to be the only thing on your mind.
struct DeckCard: View {
    let card: DayDeck.Card
    let running: RunningTask?
    /// -1 dragged fully to "Later", 1 fully to "Done".
    let pull: Double
    let onStart: () -> Void
    let onOneMore: () -> Void

    private var task: TaskItem { card.task }

    private var detail: String? {
        if task.hasNotes { return task.notes }
        return task.recurrence == .once ? nil : RecurrenceEngine.cadence(task, calendar: Clock.calendar)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Each hint sits on the edge that stays on screen as the card goes.
            HStack {
                ZStack(alignment: .leading) {
                    Text(card.place)
                        .foregroundStyle(.secondary)
                        .opacity(1 - max(0, pull))
                    hint("Done", symbol: "checkmark", strength: pull)
                }
                Spacer()
                hint("Later", symbol: "arrow.uturn.down", strength: -pull)
            }
            .font(.subheadline)

            Text(task.title)
                .font(.largeTitle.bold())
                .tracking(-0.6)
                .lineLimit(4)
                .minimumScaleFactor(0.6)
                .padding(.top, 14)

            if let detail {
                Text(detail)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .padding(.top, 10)
            }

            Spacer(minLength: 16)

            if task.isBatch {
                ThinBar(done: task.batchFraction, height: 4)
                    .padding(.bottom, 14)
            }

            HStack {
                figure
                    .font(.system(size: 34, weight: .light))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Button(task.isBatch ? "One more" : running == nil ? "Start" : "Stop",
                       action: task.isBatch ? onOneMore : onStart)
                    .font(.headline)
                    .foregroundStyle(Color(.systemBackground))
                    .padding(.horizontal, 24)
                    .frame(minHeight: 48)
                    .background(.primary, in: .capsule)
                    .buttonStyle(.plain)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { face }
        .clipShape(.rect(cornerRadius: 34))
        .overlay {
            RoundedRectangle(cornerRadius: 34).strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.5)
        }
        .contentShape(.rect(cornerRadius: 34))
        // Keeps the button its own size to VoiceOver, not the whole card's.
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func hint(_ title: String, symbol: String, strength: Double) -> some View {
        if strength > 0 {
            Label(title, systemImage: symbol)
                .fontWeight(.semibold)
                .opacity(strength)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var figure: some View {
        if task.isBatch {
            Text("\(task.batchDone) of \(task.batchTotal)")
        } else if let running {
            TimelineView(.periodic(from: running.since, by: 1)) { context in
                Text(countdown(running.seconds(at: context.date)))
            }
        } else {
            Text(Clock.durationString(task.estimateMinutes))
        }
    }

    private func countdown(_ spent: Int) -> String {
        let left = task.estimateMinutes * 60 - spent
        let size = abs(left)
        return (left < 0 ? "+" : "") + "\(size / 60):" + String(format: "%02d", size % 60)
    }

    /// Fills from the bottom while the task is being timed.
    private var face: some View {
        ZStack(alignment: .bottom) {
            Color(.secondarySystemGroupedBackground)
            if let running {
                TimelineView(.periodic(from: running.since, by: 1)) { context in
                    let share = Double(running.seconds(at: context.date)) / Double(max(1, task.estimateMinutes) * 60)
                    Color(.tertiarySystemFill)
                        .scaleEffect(y: min(1, share), anchor: .bottom)
                        .animation(.linear(duration: 1), value: share)
                }
            }
        }
    }
}
