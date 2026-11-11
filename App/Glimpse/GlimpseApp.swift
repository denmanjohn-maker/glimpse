import SwiftUI
import Combine

@main
struct GlimpseApp: App {
    @State private var model = AppModel.shared
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            SearchView(model: model)
                #if os(macOS)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                    ExternalDisplayWindow.shared.screensChanged(model: model)
                    model.displayChanges += 1
                }
                #endif
        }
        .commands {
            SlideshowCommands(model: model)
        }
        #if os(macOS)
        Settings {
            SettingsView(model: model)
                .frame(width: 480, height: 760)
        }
        #endif
    }
}
