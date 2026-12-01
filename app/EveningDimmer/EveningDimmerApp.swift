import SwiftUI

@main
struct EveningDimmerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("Evening Dimmer", systemImage: "sun.horizon") {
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
