import SwiftUI
import Combine

@main
struct GlimpseApp: App {
    @State private var model = AppModel.shared
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    init() {
        // Keep URL responses (thumbnails, search results) in memory only, so
        // Incognito searches never reach the disk, and drop whatever older
        // builds left in the on-disk cache. Done before any request is made.
        URLCache.shared.removeAllCachedResponses()
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            WindowRoot(model: model)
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
