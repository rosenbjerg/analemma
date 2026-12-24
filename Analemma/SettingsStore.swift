import DimmerCore
import Foundation
import os

struct SettingsStore {
    let url = URL.applicationSupportDirectory.appending(components: "Analemma", "settings.json")
    private let log = Logger(subsystem: "dk.analemma", category: "settings")

    func load() -> (Settings, error: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return (Settings.initial, (try? save(.initial)).map { nil } ?? "Cannot write \(url.path)")
        }
        do {
            return (try JSONDecoder().decode(Settings.self, from: Data(contentsOf: url)), nil)
        } catch {
            let invalid = url.deletingPathExtension().appendingPathExtension("invalid.json")
            try? FileManager.default.removeItem(at: invalid)
            try? FileManager.default.moveItem(at: url, to: invalid)
            log.error("Cannot read \(url.path, privacy: .public): \(error, privacy: .public)")
            try? save(.initial)
            return (Settings.initial, "settings.json could not be read and was moved to \(invalid.lastPathComponent); the defaults are in use")
        }
    }

    func save(_ settings: Settings) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: url, options: .atomic)
    }
}
