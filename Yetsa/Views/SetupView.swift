import SwiftUI
import SwiftData
import UserNotifications
import AlarmKit
import CoreLocation
import UniformTypeIdentifiers

/// The scaffold lives here. Everything else in the app is derived from it, so
/// this is the only screen that ever needs correcting when life changes shape.
struct SetupView: View {
    @Query private var schedules: [DaySchedule]
    @Query private var leaves: [LeavePeriod]
    @Query private var places: [WorkPlace]
    @Query private var tasks: [TaskItem]
    @Environment(\.modelContext) private var modelContext

    @State private var isAuthorized = false
    @State private var alarmState: AlarmManager.AuthorizationState = .notDetermined
    @State private var alarmCount = 0
    /// Which alarms are on. Held here rather than in each row: a dynamic
    /// `@AppStorage` key is only read when a view is first created, which
    /// makes rows inside a ForEach unreliable.
    @State private var enabledAlarms: Set<String> = []
    @State private var exportJSON: URL?
    @State private var exportCSV: URL?
    @State private var showingErase = false
    @State private var exportProblem: String?
    @AppStorage(PublicHoliday.defaultsKey) private var takesHolidays = true
    @State private var isAddingLeave = false
    @State private var editingLeave: LeavePeriod?

    /// Writes both files to the temporary directory so the share sheet has
    /// a real URL to offer. Cheap enough to redo whenever Setup appears.
    private func prepareExports() {
        exportProblem = nil
        do {
            let place = places.first
            let json = try DataExport.json(tasks: tasks, schedules: ordered, place: place, leaves: leaves)
            exportJSON = try DataExport.write(json, named: DataExport.filename(extension: "json"))

            let csv = DataExport.completionsCSV(tasks: tasks, calendar: Clock.calendar)
            exportCSV = try DataExport.write(Data(csv.utf8), named: DataExport.filename(extension: "csv"))
        } catch {
            exportJSON = nil
            exportCSV = nil
            exportProblem = "Could not prepare the export. \(error.localizedDescription)"
        }
    }

    private func binding(for kind: AlarmKind) -> Binding<Bool> {
        Binding(
            get: { enabledAlarms.contains(kind.rawValue) },
            set: { isOn in
                if isOn {
                    enabledAlarms.insert(kind.rawValue)
                } else {
                    enabledAlarms.remove(kind.rawValue)
                }
                UserDefaults.standard.set(isOn, forKey: kind.defaultsKey)
                Task { @MainActor in
                    alarmCount = await AlertSync.refresh()
                }
            }
        )
    }

    private var alarmFooter: String {
        switch alarmState {
        case .authorized where alarmCount > 0:
            "Alarms sound through silent mode and through a Focus, unlike reminders. \(alarmCount) scheduled."
        case .authorized:
            "Alarms sound through silent mode and through a Focus. None are switched on yet."
        case .denied:
            "Alarms were turned down. Allow them for Yetsa in Settings → Yetsa if you change your mind."
        case .notDetermined:
            "Reminders can be silenced by a Focus and slept through. Alarms cannot — these three are the ones worth waking for."
        @unknown default:
            "Alarms sound through silent mode and through a Focus."
        }
    }

    /// There is one workplace. Make it on first look rather than seeding it,
    /// so an unused install carries no location row at all.
    private var workPlace: WorkPlace {
        if let existing = places.first { return existing }
        let place = WorkPlace()
        modelContext.insert(place)
        return place
    }

    private var ordered: [DaySchedule] {
        Weekday.orderedMondayFirst.compactMap { weekday in
            schedules.first { $0.weekday == weekday }
        }
    }

    /// The form has already asked for new alarms; this waits its turn behind
    /// that and picks up the count, and the export picks up the leave.
    private func recount() {
        prepareExports()
        Task { @MainActor in alarmCount = await AlertSync.refresh(force: false) }
    }

    private var leaveSection: some View {
        Section {
            ForEach(LeaveCalendar(leaves).unfinished(from: .now)) { period in
                Button { editingLeave = period } label: {
                    LeaveRow(period: period)
                }
            }
            Button { isAddingLeave = true } label: {
                Label("Add leave", systemImage: "beach.umbrella")
            }
            NavigationLink {
                HolidaysView()
            } label: {
                HStack {
                    Label("Public holidays", systemImage: "calendar")
                    Spacer()
                    Text(takesHolidays ? "South Africa" : "Off")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Days off")
        } footer: {
            Text("Work alarms and reminders stay quiet on leave and public holidays, and start again by themselves afterwards.")
        }
    }

    var body: some View {
        NavigationStack {
            List {
                leaveSection

                Section {
                    ForEach(ordered) { schedule in
                        NavigationLink {
                            DayScheduleEditor(schedule: schedule)
                        } label: {
                            DayScheduleRow(schedule: schedule)
                        }
                    }
                } header: {
                    Text("Your week")
                } footer: {
                    Text("Windows, budgets and reminders are all worked out from these times. Change a day here and the whole app follows.")
                }

                Section {
                    if !isAuthorized {
                        Button {
                            Task { @MainActor in
                                isAuthorized = await NotificationScheduler.requestAuthorization()
                                if isAuthorized {
                                    await AlertSync.refresh()
                                }
                            }
                        } label: {
                            Label("Turn on reminders", systemImage: "bell.badge")
                        }
                    }

                    ForEach(NotificationKind.allCases) { kind in
                        NotificationToggleRow(kind: kind) {
                            Task { @MainActor in
                                await AlertSync.refresh()
                            }
                        }
                        .disabled(!isAuthorized)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text(isAuthorized
                         ? "Each reminder is pinned to a point in your day rather than a clock time, so Friday's earlier knock-off needs no separate setting."
                         : "Reminders are off. Turn them on to get the morning run-through and the departure warning.")
                }

                Section {
                    if alarmState != .authorized {
                        Button {
                            Task { @MainActor in
                                alarmState = await AlarmScheduler.requestAuthorization()
                                alarmCount = await AlertSync.refresh()
                            }
                        } label: {
                            Label("Allow alarms", systemImage: "alarm.waves.left.and.right")
                        }
                        .disabled(alarmState == .denied)
                    }

                    ForEach(AlarmKind.userFacing) { kind in
                        AlarmToggleRow(
                            kind: kind,
                            summary: AlarmScheduler.summary(kind, schedules: ordered, calendar: Clock.calendar),
                            isOn: binding(for: kind)
                        )
                        .disabled(alarmState != .authorized)
                    }
                } header: {
                    Text("Alarms")
                } footer: {
                    Text(alarmFooter)
                }

                Section {
                    NavigationLink {
                        WorkLocationView(place: workPlace)
                    } label: {
                        HStack {
                            Label("Work location", systemImage: "building.2")
                            Spacer()
                            Text(workPlace.isSet ? (workPlace.name.isEmpty ? "\(Int(workPlace.radius)) m" : workPlace.name) : "Not set")
                                .lineLimit(1)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Arriving")
                } footer: {
                    Text("Yetsa can notice you crossing into your workplace and mark the arrival, instead of assuming you got in at the time on the scaffold.")
                }

                Section {
                    if let exportJSON {
                        ShareLink(item: exportJSON) {
                            Label("Export everything (JSON)", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let exportCSV {
                        ShareLink(item: exportCSV) {
                            Label("Export the tick history (CSV)", systemImage: "tablecells")
                        }
                    }
                    if let exportProblem {
                        Text(exportProblem)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Button("Erase all data", role: .destructive) {
                        showingErase = true
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("""
                        Yetsa has no account, because it has no server — everything it \
                        knows is on this iPhone. Take a copy before you need one, and \
                        erase it here if you want it gone.
                        """)
                }

                Section {
                    LabeledContent("Stored", value: "On this iPhone only")
                    LabeledContent("Week starts", value: "Monday")
                } header: {
                    Text("About")
                } footer: {
                    Text("Yetsa — Sesotho for \"to do\". No account, no network, nothing leaves the phone.")
                }
            }
            .navigationTitle("Setup")
            .sheet(isPresented: $isAddingLeave, onDismiss: recount) { LeaveFormView(editing: nil) }
            .sheet(item: $editingLeave, onDismiss: recount) { LeaveFormView(editing: $0) }
            .confirmationDialog(
                "Erase everything on this iPhone?",
                isPresented: $showingErase,
                titleVisibility: .visible
            ) {
                Button("Erase all data", role: .destructive) {
                    DataExport.eraseEverything(in: modelContext)
                    prepareExports()
                }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("""
                    Every task, every tick and your whole week go. The starter routine \
                    comes back in their place. This cannot be undone, and there is no \
                    copy anywhere else.
                    """)
            }
            .task {
                isAuthorized = await NotificationScheduler.authorizationStatus() == .authorized
                enabledAlarms = Set(AlarmKind.userFacing.filter(\.isEnabled).map(\.rawValue))
                prepareExports()
                alarmState = AlarmScheduler.authorizationState
                alarmCount = await AlertSync.refresh(force: false)
            }
        }
    }
}

private struct LeaveRow: View {
    let period: LeavePeriod

    private func text(_ key: Int) -> String {
        Clock.date(dayKey: key, calendar: Clock.calendar)
            .formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    var body: some View {
        HStack {
            Text(period.firstDay == period.lastDay
                 ? text(period.firstDay)
                 : "\(text(period.firstDay)) – \(text(period.lastDay))")
                .foregroundStyle(Color.primary)
            Spacer()
            Text(LeaveCalendar([period]).isOnLeave(.now) ? "Now" : "Upcoming")
                .font(.caption)
                .foregroundStyle(Color.secondary)
        }
    }
}

private struct DayScheduleRow: View {
    let schedule: DaySchedule

    var body: some View {
        HStack {
            Text(schedule.name)

            Spacer()

            if schedule.isWorkday {
                let out = Clock.clockString(minutes: schedule.leaveHome, calendar: Clock.calendar)
                let back = Clock.clockString(minutes: schedule.knockOff, calendar: Clock.calendar)
                Text("\(out) – \(back)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text("Off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DayScheduleEditor: View {
    @Bindable var schedule: DaySchedule

    private var calendar: Calendar { Clock.calendar }

    var body: some View {
        List {
            Section {
                Toggle("A working day", isOn: $schedule.isWorkday)
            } footer: {
                Text(schedule.isWorkday
                     ? "Work blocks, the commute and the lunch window are all laid out."
                     : "The day splits into morning, afternoon and evening instead.")
            }

            Section("Getting up") {
                timeRow("Alarm", \.wake)
                timeRow("Out of bed", \.outOfBed)
            }

            if schedule.isWorkday {
                Section {
                    timeRow("Leave home", \.leaveHome)
                    timeRow("At work", \.arriveWork)
                } header: {
                    Text("Getting there")
                } footer: {
                    Text("The trip home is assumed to take the same \(Clock.durationString(schedule.commuteMinutes)).")
                }

                Section("At work") {
                    timeRow("Lunch", \.lunch)
                    Stepper(value: $schedule.lunchLength, in: 15...120, step: 5) {
                        HStack {
                            Text("Lunch lasts")
                            Spacer()
                            Text(Clock.durationString(schedule.lunchLength))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    timeRow("Knock off", \.knockOff)
                }
            } else {
                Section("Shape of the day") {
                    timeRow("Midday break", \.lunch)
                    timeRow("Evening starts", \.eveningStarts)
                }
            }

            Section {
                timeRow("Bed", \.bedtime)
            } footer: {
                summary
            }
        }
        .navigationTitle(schedule.name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            Task { @MainActor in
                await AlertSync.refresh()
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            if schedule.isWorkday {
                Text("Morning window: \(Clock.durationString(schedule.morningCapacity)) between getting up and the door.")
                Text("Alarm buys you \(Clock.durationString(schedule.snoozeBuffer)) before you have to move.")
                Text("Evening window: \(Clock.durationString(max(0, schedule.bedtime - schedule.homeAgain))) from walking in to lights out.")
            } else {
                Text("A free day: \(Clock.durationString(max(0, schedule.bedtime - schedule.outOfBed))) from getting up to lights out.")
            }
        }
        .font(.caption2)
    }

    private func timeRow(_ label: String, _ keyPath: ReferenceWritableKeyPath<DaySchedule, Int>) -> some View {
        DatePicker(
            label,
            selection: binding(keyPath),
            displayedComponents: .hourAndMinute
        )
    }

    /// Bridges minutes-from-midnight to the date a picker wants.
    private func binding(_ keyPath: ReferenceWritableKeyPath<DaySchedule, Int>) -> Binding<Date> {
        Binding(
            get: { Clock.date(on: .now, minutes: schedule[keyPath: keyPath], calendar: calendar) },
            set: { schedule[keyPath: keyPath] = Clock.minutesFromMidnight($0, calendar: calendar) }
        )
    }
}

private struct NotificationToggleRow: View {
    let kind: NotificationKind
    let onChange: () -> Void

    @AppStorage private var isOn: Bool

    init(kind: NotificationKind, onChange: @escaping () -> Void) {
        self.kind = kind
        self.onChange = onChange
        _isOn = AppStorage(wrappedValue: true, kind.defaultsKey)
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Label(kind.label, systemImage: kind.symbol)
                Text(kind.blurb)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: isOn) { _, _ in onChange() }
    }
}

private struct AlarmToggleRow: View {
    let kind: AlarmKind
    let summary: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Label(kind.label, systemImage: kind.symbol)
                Text(isOn ? summary : kind.blurb)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
