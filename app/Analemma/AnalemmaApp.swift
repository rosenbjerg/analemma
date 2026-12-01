import SwiftUI

@main
struct AnalemmaApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("Analemma", systemImage: "sun.horizon") {
            MenuView()
                .environment(model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
