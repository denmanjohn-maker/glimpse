import SwiftUI
import GlimpseCore

/// Full screen slideshow that auto-advances every `interval` seconds.
///
/// Controls: tap to show/hide the overlay, swipe or arrow keys to navigate,
/// space to play/pause and escape to close.
struct SlideshowView: View {
    @State private var slideshow: Slideshow
    @State private var showControls = true
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(images: [ImageResult], startIndex: Int, interval: TimeInterval) {
        _slideshow = State(initialValue: Slideshow(images: images, startIndex: startIndex, interval: interval))
    }

    /// Restarts the auto-advance timer whenever the slide or play state changes.
    private struct TimerKey: Hashable {
        let image: URL?
        let isPlaying: Bool
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image = slideshow.current {
                SlideView(image: image) {
                    slideshow.remove(image)
                }
                .id(image.id)
                .transition(.opacity)
            } else {
                ContentUnavailableView("No Images", systemImage: "photo", description: Text("None of the images could be loaded."))
                    .foregroundStyle(.white)
            }

            if showControls {
                controls
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: slideshow.current)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation { showControls.toggle() }
        }
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < 0 {
                    slideshow.advance()
                } else {
                    slideshow.goBack()
                }
            }
        )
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
            dismiss()
            return .handled
        }
        .onAppear { isFocused = true }
        .task(id: TimerKey(image: slideshow.current?.id, isPlaying: slideshow.isPlaying)) {
            guard slideshow.isPlaying else { return }
            try? await Task.sleep(for: .seconds(slideshow.interval))
            guard !Task.isCancelled else { return }
            slideshow.advance()
        }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #else
        .frame(minWidth: 640, minHeight: 480)
        #endif
    }

    private var controls: some View {
        VStack {
            HStack {
                Button {
                    dismiss()
                } label: {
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
                    slideshow.goBack()
                } label: {
                    Label("Previous", systemImage: "backward.fill")
                }
                .disabled(!slideshow.hasPrevious)

                Button {
                    slideshow.togglePlayback()
                } label: {
                    Label(slideshow.isPlaying ? "Pause" : "Play", systemImage: slideshow.isPlaying ? "pause.fill" : "play.fill")
                }
                .disabled(slideshow.isEmpty)

                Button {
                    slideshow.advance()
                } label: {
                    Label("Next", systemImage: "forward.fill")
                }
                .disabled(!slideshow.hasNext)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .font(.title2)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.8), radius: 4)
        .padding(24)
    }
}

private struct SlideView: View {
    let image: ImageResult
    let onFailure: () -> Void

    var body: some View {
        AsyncImage(url: image.imageURL) { phase in
            switch phase {
            case .success(let loaded):
                loaded
                    .resizable()
                    .scaledToFit()
            case .failure:
                // Skip images that cannot be loaded (hotlink protection, 404s, ...).
                Color.clear.onAppear(perform: onFailure)
            default:
                ProgressView()
                    .tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(image.title.isEmpty ? "Image" : image.title)
    }
}
