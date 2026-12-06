import SwiftUI
import GlimpseCore

/// Slideshow that fills the window (the whole screen on iPad, and on the Mac
/// while the window is full screen) and auto-advances every `interval` seconds.
///
/// Controls: tap or move the pointer to show the overlay, swipe or ← / → to
/// navigate, ↑ / ↓ to change the seconds per image, space to play/pause and
/// escape to close.
struct SlideshowView: View {
    @Bindable var model: AppModel
    @State private var slideshow: Slideshow
    @State private var showControls = true
    /// The slide whose image has finished loading and is on screen.
    @State private var displayedID: URL?
    /// Bumped on every interaction to restart the controls' auto-hide timer.
    @State private var interaction = 0
    /// Identifies this slideshow as the one feeding the second display.
    @State private var outputID = UUID()
    #if os(macOS)
    /// The window this slideshow took full screen, to restore on close.
    @State private var fullScreenWindow: NSWindow?
    /// When pointer movement last counted as an interaction.
    @State private var lastHover = Date.distantPast
    #else
    @State private var showingAirPlayHelp = false
    #endif
    @FocusState private var isFocused: Bool
    @Environment(\.openURL) private var openURL
    @State private var saveRequest: ImageResult?

    /// The tab's results, in their original order.
    private let images: [ImageResult]
    private let onClose: () -> Void

    init(model: AppModel, images: [ImageResult], startIndex: Int, onClose: @escaping () -> Void) {
        self.model = model
        self.images = images
        var slideshow = Slideshow(
            images: images,
            startIndex: startIndex,
            interval: model.slideInterval,
            loops: model.loopSlides
        )
        if model.shuffleSlides { slideshow.shuffle() }
        _slideshow = State(initialValue: slideshow)
        self.onClose = onClose
    }

    /// Restarts the auto-advance timer whenever the slide, its load state, the
    /// play state or the interval changes. The countdown starts once the image
    /// is visible, so slow downloads do not eat into a slide's time on screen.
    private struct TimerKey: Hashable {
        let image: URL?
        let isReady: Bool
        let isPlaying: Bool
        let interval: TimeInterval
    }

    private struct ControlsKey: Hashable {
        let interaction: Int
        let isVisible: Bool
        let isPlaying: Bool
    }

    private var isCurrentDisplayed: Bool {
        displayedID != nil && displayedID == slideshow.current?.id
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = slideshow.current {
                SlideView(
                    image: image,
                    kenBurnsDuration: model.transition == .kenBurns ? slideshow.interval : nil,
                    onLoaded: {
                        displayedID = image.id
                        // Pick the effect for the change that follows this slide.
                        model.activeTransition = model.transition.resolved()
                    },
                    onFailure: {
                        // Skip images that cannot be loaded (hotlink protection, 404s, ...).
                        slideshow.remove(image)
                    }
                )
                .id(image.id)
                .transition(model.activeTransition.transition)
            } else {
                ContentUnavailableView("No Images", systemImage: "photo", description: Text("None of the images could be loaded."))
                    .foregroundStyle(.white)
            }

            if showControls || slideshow.isEmpty {
                controls
                    .transition(.opacity)
            }
        }
        .animation(model.activeTransition.animation, value: slideshow.current)
        .saveImage($saveRequest)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation { showControls.toggle() }
            interaction += 1
        }
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < 0 {
                    slideshow.advance()
                } else {
                    slideshow.goBack()
                }
                interaction += 1
            }
        )
        #if os(macOS)
        .onContinuousHover { phase in
            guard case .active = phase else { return }
            // A moving pointer keeps the controls up. Movement arrives many
            // times a second, so only count it twice a second.
            let now = Date()
            if !showControls {
                withAnimation { showControls = true }
            } else if now.timeIntervalSince(lastHover) < 0.5 {
                return
            }
            lastHover = now
            interaction += 1
        }
        #endif
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.rightArrow) {
            slideshow.advance()
            return .handled
        }
        .onKeyPress(.leftArrow) {
            slideshow.goBack()
            return .handled
        }
        .onKeyPress(.upArrow) {
            setInterval(slideshow.interval + 1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            setInterval(slideshow.interval - 1)
            return .handled
        }
        .onKeyPress(.space) {
            slideshow.togglePlayback()
            return .handled
        }
        .onKeyPress(.escape) {
            onClose()
            return .handled
        }
        .onAppear {
            isFocused = true
            enterFullScreen()
            // The slideshow started last feeds the second display.
            model.externalOwner = outputID
            model.externalSlide = slideshow.current
            reconnectSecondDisplay()
        }
        .onDisappear {
            // Another window's slideshow may have taken over the output since.
            if model.externalOwner == outputID {
                model.externalOwner = nil
                model.externalSlide = nil
                closeSecondDisplay()
            }
            leaveFullScreen()
        }
        .onChange(of: slideshow.current) { _, current in
            if model.externalOwner == outputID { model.externalSlide = current }
        }
        .onChange(of: model.shuffleSlides) { _, shuffled in
            // Toggled while playing: reorder now, keeping the image on screen.
            if shuffled {
                slideshow.shuffle()
            } else {
                slideshow.restoreOrder(images)
            }
        }
        .onChange(of: model.slideInterval) { _, seconds in
            // Changed from the menu bar or Settings while playing.
            slideshow.interval = seconds
        }
        .onChange(of: model.loopSlides) { _, loops in
            slideshow.loops = loops
        }
        .task(id: TimerKey(
            image: slideshow.current?.id,
            isReady: isCurrentDisplayed,
            isPlaying: slideshow.isPlaying,
            interval: slideshow.interval
        )) {
            guard slideshow.isPlaying, isCurrentDisplayed else { return }
            try? await Task.sleep(for: .seconds(slideshow.interval))
            guard !Task.isCancelled else { return }
            slideshow.advance()
        }
        .task(id: slideshow.upcoming?.id) {
            // Fetch the next slide while this one is showing.
            guard let next = slideshow.upcoming else { return }
            _ = await ImageLoader.shared.image(for: next.imageURL)
        }
        .task(id: ControlsKey(interaction: interaction, isVisible: showControls, isPlaying: slideshow.isPlaying)) {
            // Fade the controls out while playing; keep them up while paused.
            guard showControls, slideshow.isPlaying else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation { showControls = false }
        }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }

    /// Changes the seconds per image, here and as the saved setting.
    private func setInterval(_ seconds: TimeInterval) {
        slideshow.interval = seconds
        model.slideInterval = slideshow.interval
        interaction += 1
    }

    // MARK: Controls

    private var controls: some View {
        VStack {
            HStack(spacing: 24) {
                Button(action: onClose) {
                    Label("Close", systemImage: "xmark.circle.fill")
                }
                Spacer()
                timingMenu
                transitionMenu
                secondDisplayControl
                Text(slideshow.positionDescription)
                    .monospacedDigit()
            }

            Spacer()

            if let title = slideshow.current?.title, !title.isEmpty {
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 40) {
                Button {
                    // Same switch as the Slideshow menu and Settings.
                    model.shuffleSlides.toggle()
                    interaction += 1
                } label: {
                    Label("Shuffle", systemImage: model.shuffleSlides ? "shuffle.circle.fill" : "shuffle")
                }
                .disabled(slideshow.images.count < 2)

                Button {
                    slideshow.goBack()
                    interaction += 1
                } label: {
                    Label("Previous", systemImage: "backward.fill")
                }
                .disabled(!slideshow.hasPrevious)

                Button {
                    slideshow.togglePlayback()
                    interaction += 1
                } label: {
                    Label(slideshow.isPlaying ? "Pause" : "Play", systemImage: slideshow.isPlaying ? "pause.fill" : "play.fill")
                }
                .disabled(slideshow.isEmpty)

                Button {
                    slideshow.advance()
                    interaction += 1
                } label: {
                    Label("Next", systemImage: "forward.fill")
                }
                .disabled(!slideshow.hasNext)

                Button {
                    if let page = slideshow.current?.sourcePageURL {
                        slideshow.isPlaying = false
                        openURL(page)
                    }
                } label: {
                    Label("Open Source Page", systemImage: "safari")
                }
                .disabled(slideshow.current?.sourcePageURL == nil)

                if let current = slideshow.current {
                    Menu {
                        ImageActionsMenu(image: current, onSave: { image in
                            slideshow.isPlaying = false
                            saveRequest = image
                        }, showsSourcePage: false)
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .fixedSize()
                }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .font(.title2)
        .foregroundStyle(.white)
        .tint(.white)
        .shadow(color: .black.opacity(0.8), radius: 4)
        .padding(24)
    }

    /// Seconds per image: shows the current value, offers presets.
    private var timingMenu: some View {
        Menu {
            Picker("Seconds per Image", selection: Binding(
                get: { slideshow.interval },
                set: { setInterval($0) }
            )) {
                ForEach(model.intervalChoices, id: \.self) { seconds in
                    Text("\(Int(seconds)) seconds").tag(seconds)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("\(Int(slideshow.interval))s", systemImage: "timer")
                .labelStyle(.titleAndIcon)
                .monospacedDigit()
        }
        .fixedSize()
        .accessibilityLabel("Seconds per Image")
    }

    private var transitionMenu: some View {
        Menu {
            Picker("Transition", selection: $model.transition) {
                ForEach(SlideTransition.allCases) { transition in
                    Text(transition.displayName).tag(transition)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Transition", systemImage: "square.stack.3d.forward.dottedline")
        }
        .fixedSize()
    }

    // MARK: Second display / AirPlay

    private var airPlayIcon: String {
        model.externalDisplayName == nil ? "airplayvideo" : "airplayvideo.circle.fill"
    }

    @ViewBuilder
    private var secondDisplayControl: some View {
        #if os(macOS)
        let _ = model.displayChanges
        let screens = ExternalDisplayWindow.shared.otherScreens()
        Menu {
            if screens.isEmpty {
                Text("No other display connected")
                Text("For AirPlay: Control Center → Screen Mirroring,")
                Text("choose the display, then pick it here.")
            } else {
                Section("Show Slideshow On") {
                    ForEach(screens, id: \.self) { screen in
                        Button(screen.localizedName) {
                            ExternalDisplayWindow.shared.show(on: screen, model: model)
                        }
                    }
                }
            }
            if let name = model.externalDisplayName {
                Divider()
                Button("Stop Showing on \(name)") {
                    ExternalDisplayWindow.shared.close(model: model)
                    ExternalDisplayWindow.shared.remember(nil, model: model)
                }
            }
        } label: {
            Label("AirPlay and Displays", systemImage: airPlayIcon)
        }
        .fixedSize()
        #else
        Button {
            showingAirPlayHelp = true
            interaction += 1
        } label: {
            Label("AirPlay", systemImage: airPlayIcon)
        }
        .popover(isPresented: $showingAirPlayHelp) {
            VStack(alignment: .leading, spacing: 8) {
                if model.externalDisplayName != nil {
                    Label("Showing on the external display", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                    Text("The slideshow fills that screen. Controls stay here on the iPad.")
                } else {
                    Text("Show on an AirPlay display")
                        .font(.headline)
                    Text("Open Control Center, tap Screen Mirroring and choose your Apple TV or AirPlay display. Glimpse then shows the slideshow full screen there and keeps the controls on the iPad.")
                }
            }
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.primary)
            .font(.body)
            .shadow(radius: 0)
            .padding()
            .frame(width: 320)
        }
        #endif
    }

    /// Shows the slideshow again on the display chosen last time, if it is still there.
    private func reconnectSecondDisplay() {
        #if os(macOS)
        if let screen = ExternalDisplayWindow.shared.preferredScreen(model: model) {
            ExternalDisplayWindow.shared.show(on: screen, model: model)
        }
        #endif
    }

    private func closeSecondDisplay() {
        #if os(macOS)
        ExternalDisplayWindow.shared.close(model: model)
        ExternalDisplayWindow.shared.slideshowWindow = nil
        #endif
    }

    // MARK: Full screen (macOS)

    /// Takes the window full screen for the slideshow, unless it already is.
    private func enterFullScreen() {
        #if os(macOS)
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        ExternalDisplayWindow.shared.slideshowWindow = window
        guard !window.styleMask.contains(.fullScreen) else { return }
        window.toggleFullScreen(nil)
        fullScreenWindow = window
        #endif
    }

    /// Restores the window, but only if the slideshow was what made it full screen.
    private func leaveFullScreen() {
        #if os(macOS)
        // Only this slideshow's own window: another Glimpse window may be
        // full screen for its own reasons.
        guard let window = fullScreenWindow else { return }
        fullScreenWindow = nil
        if window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
        #endif
    }
}

/// One slide: downloads its image, shows it scaled to fit.
struct SlideView: View {
    let image: ImageResult
    /// When set, the image slowly zooms in over this many seconds.
    let kenBurnsDuration: TimeInterval?
    let onLoaded: () -> Void
    let onFailure: () -> Void

    @State private var loaded: PlatformImage?
    @State private var zoomed = false

    init(
        image: ImageResult,
        kenBurnsDuration: TimeInterval? = nil,
        onLoaded: @escaping () -> Void = {},
        onFailure: @escaping () -> Void = {}
    ) {
        self.image = image
        self.kenBurnsDuration = kenBurnsDuration
        self.onLoaded = onLoaded
        self.onFailure = onFailure
    }

    var body: some View {
        Group {
            if let loaded {
                Image(platformImage: loaded)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoomed ? 1.12 : 1)
            } else {
                ProgressView()
                    .tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .accessibilityLabel(image.title.isEmpty ? "Image" : image.title)
        .task(id: image.imageURL) {
            let result = await ImageLoader.shared.image(for: image.imageURL)
            // A slide that was swiped away mid-download is not a failed image.
            guard !Task.isCancelled else { return }
            if let result {
                loaded = result
                onLoaded()
                if let kenBurnsDuration {
                    // Runs a little past the slide's time so it is still
                    // moving while the next one fades in.
                    withAnimation(.linear(duration: kenBurnsDuration + 1.5)) { zoomed = true }
                }
            } else {
                onFailure()
            }
        }
    }
}
