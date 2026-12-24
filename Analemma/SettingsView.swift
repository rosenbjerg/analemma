import DimmerCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = DimmerCore.Settings.initial
    @State private var saveError: String?
    @State private var chosenStart = Start.sun

    private enum Start: Hashable {
        case sun
        case fixed
        case copy(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                List(selection: Binding(get: { page }, set: { model.settingsPage = $0 })) {
                    Label("Location", systemImage: "location").tag(AppModel.SettingsPage.location)
                    Section("Monitors") {
                        ForEach(monitors) { monitor in
                            MonitorLabel(monitor: monitor).tag(AppModel.SettingsPage.display(monitor.uuid))
                        }
                    }
                }
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            } detail: {
                Form { detail }.formStyle(.grouped)
            }
            Divider()
            HStack {
                if let error = validationError ?? saveError {
                    Text(error).foregroundStyle(.red).font(.callout)
                }
                Spacer()
                Button("Revert") { load(model.settings) }
                    .disabled(draft == model.settings)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft == model.settings || validationError != nil)
            }
            .padding()
        }
        .frame(minWidth: 760, minHeight: 600)
        .onAppear { load(model.settings) }
        .onChange(of: model.settings) { old, new in
            if draft == old { load(new) }
        }
        .onChange(of: draft) { saveError = nil }
    }

    @ViewBuilder private var detail: some View {
        switch page {
        case .location:
            Section("Location") {
                TextField("Latitude", value: $draft.location.lat, format: DegreesFormat())
                TextField("Longitude", value: $draft.location.lon, format: DegreesFormat())
                Text("Sun times are calculated for this place. It starts as an estimate from your time zone, so enter your own coordinates for accurate times.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .display(let uuid):
            if let display = Binding($draft.displays[uuid]) {
                Section {
                    TextField("Name", text: display.name)
                    LabeledContent("UUID", value: uuid).textSelection(.enabled)
                    Button("Remove schedule", role: .destructive) {
                        draft.displays[uuid] = nil
                    }
                }
                Section("Brightness") {
                    ScheduleChart(schedule: display.wrappedValue.schedule, location: draft.location)
                    Text(preview(display.wrappedValue.schedule))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                PointsEditor(points: display.schedule.points)
            } else {
                Section {
                    LabeledContent("UUID", value: uuid).textSelection(.enabled)
                    Text("This monitor has no schedule, so Analemma leaves its brightness alone.")
                        .foregroundStyle(.secondary)
                    Picker("Start from", selection: Binding(get: { start }, set: { chosenStart = $0 })) {
                        Text("Follow the sun").tag(Start.sun)
                        Text("Fixed brightness").tag(Start.fixed)
                        ForEach(draft.displays.sorted { $0.value.name < $1.value.name }, id: \.key) { other, display in
                            Text("Copy of \(display.name)").tag(Start.copy(other))
                        }
                    }
                    .pickerStyle(.radioGroup)
                    Text(startDescription).font(.caption).foregroundStyle(.secondary)
                    Button("Create schedule") {
                        draft.displays[uuid] = DisplaySettings(name: model.connected[uuid] ?? "Monitor", schedule: startSchedule)
                    }
                }
            }
        }
    }

    private var monitors: [AppModel.Row] {
        model.rows(for: draft)
    }

    private var page: AppModel.SettingsPage {
        switch model.settingsPage {
        case .location:
            .location
        case .display(let uuid) where draft.displays[uuid] != nil || model.connected[uuid] != nil:
            .display(uuid)
        default:
            monitors.first.map { .display($0.uuid) } ?? .location
        }
    }

    private var start: Start {
        if case .copy(let uuid) = chosenStart, draft.displays[uuid] == nil { .sun } else { chosenStart }
    }

    private var startSchedule: Schedule {
        switch start {
        case .sun: sunSchedule
        case .fixed: Schedule(points: [.pct(30).at("12:00")])
        case .copy(let uuid): draft.displays[uuid]?.schedule ?? sunSchedule
        }
    }

    private var sunSchedule: Schedule {
        Settings.defaultSchedule(at: draft.location, from: Date())
    }

    private var startDescription: String {
        switch start {
        case .sun: "Dim at dawn and night, brightest around solar noon and brighter in summer than in winter."
        case .fixed: "30 % all day. Change the level, or add points, after creating it."
        case .copy(let uuid): "The points of \(draft.displays[uuid]?.name ?? "that monitor"), edited separately from then on."
        }
    }

    private var selected: String? {
        if case .display(let uuid) = page { uuid } else { nil }
    }

    private var validationError: String? {
        do {
            try draft.location.validate()
        } catch {
            return error.description
        }
        let ordered = draft.displays.sorted { ($0.key == selected ? 0 : 1, $0.value.name) < ($1.key == selected ? 0 : 1, $1.value.name) }
        for (_, display) in ordered {
            do {
                try display.schedule.validate(at: draft.location, from: Date())
            } catch {
                return "\(display.name): \(error.description)"
            }
        }
        return nil
    }

    private func preview(_ schedule: Schedule) -> String {
        do {
            return formatPoints(try schedule.resolve(at: draft.location, on: Date()))
        } catch {
            return error.description
        }
    }

    private func load(_ settings: DimmerCore.Settings) {
        draft = settings
    }

    private func save() {
        saveError = model.save(draft)
    }
}

private struct MonitorLabel: View {
    let monitor: AppModel.Row

    var body: some View {
        VStack(alignment: .leading) {
            Text(monitor.name)
            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var note: String? {
        switch (monitor.isScheduled, monitor.isConnected) {
        case (true, true): nil
        case (true, false): "Not connected"
        case (false, _): "No schedule"
        }
    }
}

private struct PointsEditor: View {
    @Binding var points: [Point]

    var body: some View {
        ForEach(points.indices, id: \.self) { i in
            Section {
                PointEditor(point: Binding(
                    get: { i < points.count ? points[i] : .pct(0).at("00:00") },
                    set: { if i < points.count { points[i] = $0 } }))
                HStack {
                    Button("Move up", systemImage: "arrow.up") { points.swapAt(i, i - 1) }
                        .disabled(i == 0)
                    Button("Move down", systemImage: "arrow.down") { points.swapAt(i, i + 1) }
                        .disabled(i == points.count - 1)
                    Spacer()
                    Button("Delete", systemImage: "trash", role: .destructive) { points.remove(at: i) }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            } header: {
                Text("Point \(i + 1)")
            }
        }
        Section {
            Button("Add point", systemImage: "plus") { points.append(.pct(10).at("12:00")) }
        }
    }
}

private struct PointEditor: View {
    @Binding var point: Point

    private enum Base: Hashable {
        case clock
        case sun(SunEvent)
    }

    var body: some View {
        Picker("At", selection: base) {
            Text("A clock time").tag(Base.clock)
            ForEach(SunEvent.allCases, id: \.self) { event in
                Text(event.label).tag(Base.sun(event))
            }
        }
        if case .clock(let time) = point.at.base {
            ClockPicker(label: "Time", time: Binding(get: { time }, set: { point.at.base = .clock($0) }))
        }
        LabeledContent("Shifted by") {
            HStack {
                TextField("Minutes", value: $point.at.offset, format: .number).labelsHidden().frame(width: 60)
                Text("min")
            }
        }
        OptionalClockPicker(label: "Not before", time: $point.at.notBefore)
        OptionalClockPicker(label: "Not after", time: $point.at.notAfter)
        LabeledContent("Brightness") {
            HStack {
                TextField("Winter", value: $point.level.winter, format: .number).frame(width: 50)
                Text("% in winter,")
                TextField("Summer", value: $point.level.summer, format: .number).frame(width: 50)
                Text("% in summer")
            }
            .labelsHidden()
        }
    }

    private var base: Binding<Base> {
        Binding {
            switch point.at.base {
            case .clock: .clock
            case .sun(let event): .sun(event)
            }
        } set: { base in
            switch base {
            case .clock: point.at.base = .clock("12:00")
            case .sun(let event): point.at.base = .sun(event)
            }
        }
    }
}

private struct OptionalClockPicker: View {
    let label: String
    @Binding var time: ClockTime?

    var body: some View {
        Toggle(label, isOn: Binding(get: { time != nil }, set: { time = $0 ? (time ?? "12:00") : nil }))
        if let current = time {
            ClockPicker(label: "", time: Binding(get: { current }, set: { time = $0 }))
        }
    }
}

private struct ClockPicker: View {
    let label: String
    @Binding var time: ClockTime

    var body: some View {
        DatePicker(label, selection: date, displayedComponents: .hourAndMinute)
    }

    private var date: Binding<Date> {
        Binding {
            let calendar = Calendar.current
            let today = Date()
            return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: today)
                ?? calendar.startOfDay(for: today).addingTimeInterval(time.seconds)
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            if let time = ClockTime(hour: components.hour ?? 0, minute: components.minute ?? 0) {
                self.time = time
            }
        }
    }
}

extension SunEvent {
    var label: String {
        switch self {
        case .dawn: "Dawn"
        case .sunrise: "Sunrise"
        case .solarNoon: "Solar noon"
        case .sunset: "Sunset"
        case .dusk: "Dusk"
        }
    }
}
