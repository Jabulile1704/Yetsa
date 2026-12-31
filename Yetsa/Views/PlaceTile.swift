import SwiftUI

/// A place, closed to a number or opened into its list. The place the
/// timetable puts you in is inverted, which is the only emphasis on screen.
struct PlaceTile: View {
    let place: TaskPlaces.Place
    let isOpen: Bool
    let onToggle: () -> Void
    let onEdit: (TaskItem) -> Void
    let onDelete: (TaskItem) -> Void
    let onAdd: () -> Void

    @Environment(\.colorScheme) private var scheme

    private var innerScheme: ColorScheme {
        guard place.isHere else { return scheme }
        return scheme == .dark ? .light : .dark
    }

    private var face: Color {
        guard place.isHere else { return Color(.secondarySystemGroupedBackground) }
        return scheme == .dark ? .white : Color(white: 0.08)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                Group {
                    if isOpen { openHeader } else { closedFace }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(place.context.placeName), \(place.open.count) open")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            if isOpen { list }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.primary)
        .environment(\.colorScheme, innerScheme)
        .background(face)
        .clipShape(.rect(cornerRadius: 30))
        .shadow(color: .black.opacity(0.07), radius: 14, y: 6)
    }

    private var closedFace: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Image(systemName: place.context.symbol)
                    .font(.system(size: 21, weight: .regular))
                    .padding(.top, 6)
                Spacer()
                if !place.open.isEmpty {
                    Text("\(place.open.count)")
                        .font(.system(size: 42, weight: .thin))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 8)
            Text(place.context.placeName)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(line)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var line: String {
        let time = place.open.isEmpty ? "Nothing here" : Clock.durationString(place.minutes)
        return place.isHere ? "Now · \(time)" : time
    }

    private var openHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: place.context.symbol)
                .font(.system(size: 21, weight: .regular))
            Text(place.context.placeName)
                .font(.title2.bold())
            Spacer()
            if !place.open.isEmpty {
                Text(Clock.durationString(place.minutes))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.up")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 68)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(place.tasks) { task in
                Divider().padding(.leading, 20)
                TaskRow(task: task, day: task.lastCompletedAt ?? .now) { onEdit(task) }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 7)
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { onEdit(task) }
                        Button("Delete", systemImage: "trash", role: .destructive) { onDelete(task) }
                    }
            }
            Divider().padding(.leading, 20)
            Button(action: onAdd) {
                Label("Add a task here", systemImage: "plus")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .padding(.horizontal, 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .transition(.opacity)
    }
}

/// Two columns, except that an open tile takes the full width on top and the
/// others close up beneath it. A last tile on its own spans both columns.
struct PlacesLayout: Layout {
    struct IsOpen: LayoutValueKey { static let defaultValue = false }

    /// The height worth filling before the screen has to scroll.
    let fill: CGFloat
    private let gap: CGFloat = 10
    private let shortest: CGFloat = 124

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: frames(width: width, subviews: subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        var top: CGFloat = 0
        if let open = subviews.firstIndex(where: { $0[IsOpen.self] }) {
            let height = subviews[open].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            frames[open] = CGRect(x: 0, y: 0, width: width, height: height)
            top = height + gap
        }
        let closed = subviews.indices.filter { !subviews[$0][IsOpen.self] }
        let rows = CGFloat((closed.count + 1) / 2)
        guard rows > 0 else { return frames }

        let half = (width - gap) / 2
        let needed = closed
            .map { subviews[$0].sizeThatFits(ProposedViewSize(width: half, height: nil)).height }
            .max() ?? 0
        let height = max(shortest, needed, (fill - top - gap * (rows - 1)) / rows)
        for (slot, index) in closed.enumerated() {
            let isAlone = slot == closed.count - 1 && slot.isMultiple(of: 2)
            frames[index] = CGRect(
                x: slot.isMultiple(of: 2) ? 0 : half + gap,
                y: top + CGFloat(slot / 2) * (height + gap),
                width: isAlone ? width : half,
                height: height
            )
        }
        return frames
    }
}
