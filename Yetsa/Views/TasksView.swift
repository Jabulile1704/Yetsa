import SwiftUI
import SwiftData

/// The one-off pile, sorted by where each thing can be done. Anything that
/// repeats lives under Routines instead.
struct TasksView: View {
    private struct NewTask: Identifiable {
        let id = UUID()
        let place: TaskContext
    }

    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query private var schedules: [DaySchedule]
    @Query private var leaves: [LeavePeriod]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var now = Date.now
    @State private var openPlace: TaskContext?
    @State private var search = ""
    @State private var isSearching = false
    @State private var showingDone = false
    @State private var editing: TaskItem?
    @State private var adding: NewTask?
    @State private var scroll = ScrollPosition(edge: .top)
    @FocusState private var searchFocused: Bool

    private var here: WindowKind? {
        PlanBuilder.plan(for: now, schedules: schedules, tasks: [], leaves: leaves).currentWindow(now)?.kind
    }

    private var matches: [TaskItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return tasks
            .filter { $0.recurrence == .once && !$0.isArchived && (showingDone || $0.completions.isEmpty) }
            .filter {
                $0.title.localizedCaseInsensitiveContains(query)
                    || $0.project.localizedCaseInsensitiveContains(query)
                    || $0.notes.localizedCaseInsensitiveContains(query)
            }
            .sorted(by: TaskPlaces.isSooner)
    }

    var body: some View {
        let sorted = TaskPlaces(tasks: tasks, window: here, showingDone: showingDone, now: now)

        VStack(spacing: 0) {
            header(sorted)
                .padding(.horizontal, 20)
            if isSearching { searchField.padding(.top, 14).padding(.horizontal, 20) }

            GeometryReader { space in
                ScrollView {
                    if isSearching {
                        results
                    } else {
                        tiles(sorted, fill: space.size.height - 32)
                    }
                }
                .scrollPosition($scroll)
                .scrollIndicators(.hidden)
                // Room for the shadows inside the clip, so tiles still stop
                // short of the title when a long list scrolls.
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .contentMargins(.top, 16, for: .scrollContent)
            }
        }
        .background(Color(.systemGroupedBackground))
        .sheet(item: $editing) { TaskFormView(editing: $0) }
        .sheet(item: $adding) { TaskFormView(editing: nil, place: $0.place) }
        .sensoryFeedback(.selection, trigger: openPlace)
        .task {
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    // MARK: - Top

    private func header(_ sorted: TaskPlaces) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Tasks")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(summary(sorted.open))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    GlassIconButton(
                        symbol: showingDone ? "eye" : "eye.slash",
                        label: showingDone ? "Hide finished tasks" : "Show finished tasks"
                    ) {
                        move { showingDone.toggle() }
                    }
                    GlassIconButton(
                        symbol: isSearching ? "xmark" : "magnifyingglass",
                        label: isSearching ? "Close search" : "Search tasks"
                    ) {
                        move { isSearching.toggle() }
                        search = ""
                        searchFocused = isSearching
                    }
                    GlassIconButton(symbol: "plus", label: "Add a task") {
                        adding = NewTask(place: openPlace ?? .home)
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private func summary(_ open: [TaskItem]) -> String {
        guard !open.isEmpty else { return "Nothing on the pile" }
        return "\(open.count) open · \(Clock.durationString(open.reduce(0) { $0 + max(0, $1.estimateMinutes) }))"
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search tasks", text: $search)
                .focused($searchFocused)
                .submitLabel(.search)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: .capsule)
    }

    // MARK: - Places

    private func tiles(_ sorted: TaskPlaces, fill: CGFloat) -> some View {
        PlacesLayout(fill: fill) {
            ForEach(sorted.places) { place in
                PlaceTile(
                    place: place,
                    isOpen: openPlace == place.context,
                    onToggle: { toggle(place.context) },
                    onEdit: { editing = $0 },
                    onDelete: delete,
                    onAdd: { adding = NewTask(place: place.context) }
                )
                .layoutValue(key: PlacesLayout.IsOpen.self, value: openPlace == place.context)
                .zIndex(openPlace == place.context ? 1 : 0)
            }
        }
        .padding(.bottom, 16)
    }

    private func toggle(_ place: TaskContext) {
        move {
            openPlace = openPlace == place ? nil : place
            scroll.scrollTo(edge: .top)
        }
    }

    private func delete(_ task: TaskItem) {
        move { modelContext.delete(task) }
    }

    private func move(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84), change)
    }

    // MARK: - Search

    @ViewBuilder private var results: some View {
        if matches.isEmpty {
            if !search.isEmpty {
                ContentUnavailableView.search(text: search)
                    .padding(.top, 40)
            }
        } else {
            VStack(spacing: 0) {
                ForEach(matches) { task in
                    if task !== matches.first { Divider().padding(.leading, 50) }
                    TaskRow(task: task, day: task.lastCompletedAt ?? .now, showsContext: true) { editing = task }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 30))
        }
    }
}
