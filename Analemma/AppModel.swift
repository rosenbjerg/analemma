import AppKit
import DimmerCore
import DisplayIO
import Observation
import os
import ServiceManagement

@MainActor @Observable
final class AppModel {
    struct Row: Identifiable {
        var uuid: String
        var name: String
        var isScheduled: Bool
        var isConnected: Bool
        var id: String { uuid }
    }

    enum SettingsPage: Hashable {
        case location
        case display(String)
    }

    private(set) var settings: Settings
    private(set) var statuses: [String: DisplayController.Status] = [:]
    private(set) var scheduleErrors: [String: String] = [:]
    private(set) var message: String?
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var connected: [String: String] = [:]
    var settingsPage: SettingsPage?

    @ObservationIgnored private let store = SettingsStore()
    @ObservationIgnored private let log = Logger(subsystem: "dk.analemma", category: "app")
    @ObservationIgnored private var controllers: [String: (controller: DisplayController, task: Task<Void, Never>, generation: Int)] = [:]
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var settleTask: Task<Void, Never>?

    init() {
        (settings, message) = store.load()
        refreshConnected()
        for uuid in settings.displays.keys {
            startController(uuid)
        }
        observeSystem()
    }

    var rows: [Row] { rows(for: settings) }

    func rows(for settings: Settings) -> [Row] {
        let uuids = Set(connected.keys).union(settings.displays.keys)
        return uuids.map { uuid in
            Row(uuid: uuid, name: settings.displays[uuid]?.name ?? connected[uuid] ?? uuid,
                isScheduled: settings.displays[uuid] != nil, isConnected: connected[uuid] != nil)
        }
        .sorted { ($0.name, $0.uuid) < ($1.name, $1.uuid) }
    }

    func setManual(_ pct: Int, for uuid: String) {
        guard let controller = controllers[uuid]?.controller else { return }
        Task { await controller.setManual(pct) }
    }

    func resume(_ uuid: String) {
        guard let controller = controllers[uuid]?.controller else { return }
        Task { await controller.resume() }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            message = nil
        } catch {
            log.error("Launch at login: \(error, privacy: .public)")
            message = "Launch at login: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func save(_ settings: Settings) -> String? {
        do {
            try settings.location.validate()
        } catch {
            return error.description
        }
        for display in settings.displays.values {
            do {
                try display.schedule.validate(at: settings.location, from: Date())
            } catch {
                return "\(display.name): \(error.description)"
            }
        }
        let changed = Set(settings.displays.keys).union(self.settings.displays.keys).filter { uuid in
            settings.location != self.settings.location || settings.displays[uuid]?.schedule != self.settings.displays[uuid]?.schedule
        }
        apply(settings, restarting: changed)
        return message
    }

    private func apply(_ settings: Settings, restarting uuids: some Sequence<String>) {
        message = nil
        do {
            try store.save(settings)
        } catch {
            message = "Cannot save the settings: \(error.localizedDescription)"
            return
        }
        self.settings = settings
        for uuid in uuids {
            startController(uuid)
        }
    }

    private func startController(_ uuid: String) {
        let stopping = controllers.removeValue(forKey: uuid).map { previous in
            Task {
                await previous.controller.stop()
                previous.task.cancel()
            }
        }
        statuses[uuid] = nil
        scheduleErrors[uuid] = nil
        guard let display = settings.displays[uuid] else { return }
        do {
            try display.schedule.validate(at: settings.location, from: Date())
        } catch {
            scheduleErrors[uuid] = error.description
            return
        }
        generation += 1
        let generation = generation
        let controller = DisplayController(
            uuid: uuid, schedule: display.schedule, location: settings.location,
            open: { () async throws(DDCError) in
                await stopping?.value
                return try DDCDisplay(uuid: uuid)
            },
            onChange: { [weak self] status in
                Task { @MainActor in
                    guard let self, self.controllers[uuid]?.generation == generation else { return }
                    self.statuses[uuid] = status
                }
            })
        controllers[uuid] = (controller, Task { await controller.run() }, generation)
    }

    private func refreshConnected() {
        let names = Dictionary(NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
                .map { ($0.uint32Value, screen.localizedName) }
        }, uniquingKeysWith: { first, _ in first })
        connected = Dictionary(onlineDisplays().filter { !$0.isBuiltin }.map { ($0.uuid, names[$0.id] ?? "Monitor") },
                               uniquingKeysWith: { first, _ in first })
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reconnectWhenSettled() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnectWhenSettled() }
        })
    }

    private func reconnectWhenSettled() {
        settleTask?.cancel()
        settleTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            refreshConnected()
            for (controller, _, _) in controllers.values {
                await controller.reconnect()
            }
        }
    }
}
