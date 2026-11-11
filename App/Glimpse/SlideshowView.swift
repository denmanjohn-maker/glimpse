import SwiftUI
import GlimpseCore

/// Slideshow that fills the window (the whole screen on iPad, and on the Mac
/// while the window is full screen) and auto-advances every `interval` seconds.
///
/// Controls: tap or move the pointer to show the overlay, swipe or arrow keys
/// to navigate, space to play/pause and escape to close.
struct SlideshowView: View {
    @State private var slideshow: Slideshow
    @State private var showControls = true
    /// The slide whose image has finished loading and is on screen.
    @State private var displayedID: URL?
    /// Bumped on every interaction to restart the controls' auto-hide timer.
    @State private var interaction = 0
    #if os(macOS)
    /// The window this slideshow took full screen, to restore on close.
    @State private var fullScreenWindow: NSWindow?
    /// When pointer movement last counted as an interaction.
    @State private var lastHover = Date.distantPast
    #endif
    @FocusState private var isFocused: Bool
    @Environment(\.openURL) private var openURL

    private let onClose: () -> Void

    init(
        images: [ImageResult],
        startIndex: Int,
        interval: TimeInterval,
        loops: Bool,
        shuffled: Bool,
        onClose: @escaping () -> Void
    ) {
        var slideshow = Slideshow(images: images, startIndex: startIndex, interval: interval, loops: loops)
        if shuffled { slideshow.shuffle() }
        _slideshow = State(initialValue: slideshow)
        self.onClose = onClose
    }

    /// Restarts the auto-advance timer whenever the slide, its load state or
    /// the play state changes. The countdown starts once the image is visible,
    /// so slow downloads do not eat into a slide's time on screen.
    private struct TimerKey: Hashable {
        let image: URL?
        let isReady: Bool
        let isPlaying: Bool
    }

    private struct ControlsKey: Hashable {
        let interaction: Int
        let isVisible: Bool
        let isPlaying: Bool
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = slideshow.current {
                SlideView(image: image) {
                    displayedID = image.id
                } onFailure: {
                    // Skip images that cannot be loaded (hotlink protection, 404s, ...).
                    slideshow.remove(image)
                }
                .id(image.id)
                .transition(.opacity)
            } else {
                ContentUnavailableView("No Images", systemImage: "photo", description: Text("None of the images could be loaded."))
                    .foregroundStyle(.white)
            }

            if showControls || slideshow.isEmpty {
                controls
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: slideshow.current)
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
        }
        .onDisappear(perform: leaveFullScreen)
        .task(id: TimerKey(
            image: slideshow.current?.id,
            isReady: displayedID != nil && displayedID == slideshow.current?.id,
            isPlaying: slideshow.isPlaying
        )) {
            guard slideshow.isPlaying, displayedID != nil, displayedID == slideshow.current?.id else { return }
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

    private var controls: some View {
        VStack {
            HStack {
                Button(action: onClose) {
                    Label("Close", systemImage: "xmark.circle.fill")
                }
                Spacer()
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
                    slideshow.shuffle()
                    interaction += 1
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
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
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .font(.title2)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.8), radius: 4)
        .padding(24)
    }

    // MARK: Full screen (macOS)

    /// Takes the window full screen for the slideshow, unless it already is.
    private func enterFullScreen() {
        #if os(macOS)
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow, !window.styleMask.contains(.fullScreen) else { return }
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

private struct SlideView: View {
    let image: ImageResult
    let onLoaded: () -> Void
    let onFailure: () -> Void

    @State private var loaded: PlatformImage?

    var body: some View {
        Group {
            if let loaded {
                Image(platformImage: loaded)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView()
                    .tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(image.title.isEmpty ? "Image" : image.title)
        .task(id: image.imageURL) {
            let result = await ImageLoader.shared.image(for: image.imageURL)
            // A slide that was swiped away mid-download is not a failed image.
            guard !Task.isCancelled else { return }
            if let result {
                loaded = result
                onLoaded()
            } else {
                onFailure()
            }
        }
    }
}
