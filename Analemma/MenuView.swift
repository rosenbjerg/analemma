import AppKit
import DimmerCore
import SwiftUI

struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.red)
            }
            if model.rows.isEmpty {
                Text("No external monitors").foregroundStyle(.secondary)
            }
            ForEach(model.rows) { row in
                DisplayRow(row: row)
            }
            Divider()
            Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            HStack {
                Button("Schedules…") { showSchedules(openSettings) }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding()
        .frame(width: 320)
    }
}

private struct DisplayRow: View {
    let row: AppModel.Row
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @State private var dragged: Double?
    @State private var isDragging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(row.name).font(.headline)
                Spacer()
                if row.isScheduled {
                    Button("Edit schedule", systemImage: "slider.horizontal.3") { editSchedule() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Edit schedule")
                }
            }
            if !row.isScheduled {
                Button("Set up schedule…") { editSchedule() }
            } else if let error = model.scheduleErrors[row.uuid] {
                Text("Schedule error: \(error)").font(.caption).foregroundStyle(.red)
            } else {
                let status = model.statuses[row.uuid]
                HStack {
                    Slider(
                        value: Binding(get: { dragged ?? Double(status?.current ?? 0) }, set: { dragged = $0 }),
                        in: 0...100, step: 1
                    ) { editing in
                        isDragging = editing
                        if !editing, let dragged { model.setManual(Int(dragged), for: row.uuid) }
                    }
                    .disabled(status?.current == nil)
                    Text(status?.current.map { "\($0) %" } ?? "–")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                .onChange(of: status) {
                    if !isDragging || status?.current == nil { dragged = nil }
                }
                StatusLine(uuid: row.uuid, status: status)
            }
        }
    }

    private func editSchedule() {
        model.settingsPage = .display(row.uuid)
        showSchedules(openSettings)
    }
}

@MainActor private func showSchedules(_ openSettings: OpenSettingsAction) {
    NSApplication.shared.activate()
    openSettings()
}

private struct StatusLine: View {
    let uuid: String
    let status: DisplayController.Status?
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch status?.mode {
            case nil, .starting:
                Text("Starting…")
            case .following:
                Text("Following the schedule\(status?.target.map { " · target \($0) %" } ?? "")")
            case .manual(let until):
                HStack {
                    Text("Manual until \(until, format: .dateTime.hour().minute())")
                    Button("Resume") { model.resume(uuid) }
                        .buttonStyle(.link)
                }
            case .unavailable(let reason):
                Text("Unavailable: \(reason)")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
