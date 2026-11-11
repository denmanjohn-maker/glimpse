import SwiftUI

@main
struct GlimpseApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            SearchView(model: model)
        }
        #if os(macOS)
        Settings {
            SettingsView(model: model)
                .frame(width: 480, height: 680)
        }
        #endif
    }
}
