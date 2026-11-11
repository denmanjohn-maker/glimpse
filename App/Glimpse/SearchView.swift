import SwiftUI
import GlimpseCore

/// Identifies a slideshow presentation starting at a given result.
struct SlideshowRequest: Identifiable, Hashable {
    let id = UUID()
    let startIndex: Int
}

/// Main screen: search field, provider picker and a grid of results.
struct SearchView: View {
    @Bindable var model: AppModel
    @State private var slideshow: SlideshowRequest?
    #if os(iOS)
    @State private var showingSettings = false
    #endif

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 8)]

    var body: some View {
        #if os(macOS)
        // The slideshow covers the whole window; the search UI stays alive
        // underneath so the results and scroll position survive.
        ZStack {
            searchStack
            if let request = slideshow {
                slideshowView(for: request)
                    .id(request.id)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: slideshow)
        .frame(minWidth: 640, minHeight: 480)
        #else
        searchStack
            .fullScreenCover(item: $slideshow) { request in
                slideshowView(for: request)
            }
            .sheet(isPresented: $showingSettings) {
                NavigationStack {
                    SettingsView(model: model)
                        .navigationTitle("Settings")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showingSettings = false }
                            }
                        }
                }
            }
        #endif
    }

    private var searchStack: some View {
        NavigationStack {
            content
                .navigationTitle("Glimpse")
                .searchable(text: $model.query, prompt: "Search for images")
                .onSubmit(of: .search) { model.search() }
                .toolbar { toolbar }
                #if os(macOS)
                .toolbar(slideshow == nil ? .automatic : .hidden, for: .windowToolbar)
                #endif
        }
        .onChange(of: model.providerKind) {
            // Show the same search on the newly picked engine.
            if model.hasSearched { model.search() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            ContentUnavailableView(
                "Search for Images",
                systemImage: "photo.on.rectangle.angled",
                description: Text("Enter a search term to build a slideshow from \(model.providerKind.displayName) image results.")
            )
        case .searching:
            ProgressView("Searching \(model.providerKind.displayName)…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("No Slideshow", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            }
        case .loaded:
            resultsGrid
        }
    }

    private var resultsGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Array(model.results.enumerated()), id: \.element.id) { index, image in
                    Button {
                        slideshow = SlideshowRequest(startIndex: index)
                    } label: {
                        ThumbnailView(image: image)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                slideshow = SlideshowRequest(startIndex: 0)
            } label: {
                Label("Play Slideshow", systemImage: "play.rectangle")
            }
            .disabled(model.results.isEmpty || model.phase != .loaded)
        }
        ToolbarItem {
            Picker("Search Provider", selection: $model.providerKind) {
                ForEach(SearchProviderKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.menu)
        }
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showingSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
        }
        #endif
    }

    private func slideshowView(for request: SlideshowRequest) -> some View {
        SlideshowView(
            images: model.results,
            startIndex: request.startIndex,
            interval: model.slideInterval,
            loops: model.loopSlides,
            shuffled: model.shuffleSlides
        ) {
            slideshow = nil
        }
    }
}

private struct ThumbnailView: View {
    let image: ImageResult

    var body: some View {
        AsyncImage(url: image.thumbnailURL ?? image.imageURL) { phase in
            switch phase {
            case .success(let loaded):
                loaded
                    .resizable()
                    .scaledToFill()
            case .failure:
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            default:
                ProgressView()
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .frame(height: 160)
        .background(Color.secondary.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel(image.title.isEmpty ? "Image" : image.title)
    }
}
