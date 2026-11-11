import SwiftUI
import GlimpseCore

/// What a second display shows: the current slide, full screen, no controls.
///
/// AirPlay has no API for sending arbitrary app content to a receiver; an
/// AirPlay destination reaches the app as an extra display once the user
/// turns on Screen Mirroring. On iPad the system hands the app a scene for
/// that display; on the Mac it appears as another `NSScreen`.
struct ExternalDisplayView: View {
    var model: AppModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = model.externalSlide {
                SlideView(
                    image: image,
                    kenBurnsDuration: model.transition == .kenBurns ? model.slideInterval : nil
                )
                .id(image.id)
                .transition(model.activeTransition.transition)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 64))
                    Text("Glimpse")
                        .font(.largeTitle)
                    Text("Start a slideshow to show it here.")
                }
                .foregroundStyle(.white.opacity(0.5))
            }
        }
        .animation(model.activeTransition.animation, value: model.externalSlide)
    }
}

#if os(macOS)

/// A borderless window that covers one screen with `ExternalDisplayView`.
@MainActor
final class ExternalDisplayWindow {
    static let shared = ExternalDisplayWindow()

    private var window: NSWindow?
    private var screenNumber: NSNumber?

    static func number(of screen: NSScreen) -> NSNumber? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    }

    /// Screens other than the one `window` is on.
    static func otherScreens(than window: NSWindow?) -> [NSScreen] {
        let own = (window ?? NSApp.keyWindow ?? NSApp.mainWindow)?.screen ?? NSScreen.main
        return NSScreen.screens.filter { $0 != own }
    }

    func show(on screen: NSScreen, model: AppModel) {
        close(model: model)
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        // Above that screen's menu bar and Dock.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.contentView = NSHostingView(rootView: ExternalDisplayView(model: model))
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        self.window = window
        screenNumber = Self.number(of: screen)
        model.externalDisplayName = screen.localizedName
        model.preferredExternalDisplay = screen.localizedName
    }

    func close(model: AppModel) {
        window?.orderOut(nil)
        window = nil
        screenNumber = nil
        model.externalDisplayName = nil
    }

    /// Call when displays are connected, removed or rearranged.
    func screensChanged(model: AppModel) {
        guard let window else { return }
        if let screen = NSScreen.screens.first(where: { Self.number(of: $0) == screenNumber }) {
            window.setFrame(screen.frame, display: true)
        } else {
            // The display (for example the AirPlay receiver) went away.
            close(model: model)
        }
    }
}

#else

/// Routes the scene iPadOS creates for an external display (a wired display,
/// or an AirPlay receiver while Screen Mirroring is on) to `ExternalDisplayView`.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
        }
        return configuration
    }
}

final class ExternalDisplaySceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: ExternalDisplayView(model: AppModel.shared))
        window.isHidden = false
        self.window = window
        AppModel.shared.externalDisplayName = "External Display"
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        AppModel.shared.externalDisplayName = nil
    }
}

#endif
