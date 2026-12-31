import SwiftUI

struct HolidaysView: View {
    @AppStorage(PublicHoliday.defaultsKey) private var isOn = true

    private var upcoming: [PublicHoliday] {
        PublicHoliday.upcoming(from: Clock.dayKey(.now, calendar: Clock.calendar), count: 14)
    }

    var body: some View {
        List {
            Section {
                Toggle("Take public holidays off", isOn: $isOn)
            } footer: {
                Text("Turn this off if you work through them. A once-off holiday, like an election day, has to be added as leave.")
            }

            Section("Coming up") {
                ForEach(upcoming, id: \.self) { holiday in
                    LabeledContent(holiday.name) {
                        Text(Clock.date(dayKey: holiday.dayKey, calendar: Clock.calendar)
                            .formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                    }
                }
            }
        }
        .navigationTitle("Public holidays")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: isOn) { _, _ in
            Task { @MainActor in await AlertSync.refresh() }
        }
    }
}
