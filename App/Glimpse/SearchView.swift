import SwiftUI
import GlimpseCore

/// Identifies a slideshow presentation starting at a given result.
struct SlideshowRequest: Identifiable, Hashable {
    let id = UUID()
    let startIndex: Int
}

/// One tab: search field, provider picker and a grid of results.
struct SearchView: View {
    @Bindable var model: AppModel
    let tabs: SearchTabs
    @Bindable var session: SearchSession
    @State private var slideshow: SlideshowRequest?
    @State private var saveRequest: ImageResult?
    @FocusState private var searchFocused: Bool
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
            VStack(spacing: 0) {
                if tabs.tabs.count > 1 {
                    TabStrip(tabs: tabs)
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle("Glimpse")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .saveImage($saveRequest)
            .onAppear { if session.results.isEmpty { searchFocused = true } }
            .onChange(of: session.focusSearchRequests) {
                // A slideshow covers the search box (and on the Mac hides
                // the toolbar holding it): close it first.
                slideshow = nil
                Task { @MainActor in searchFocused = true }
            }
            #if os(macOS)
            .toolbar(slideshow == nil ? .automatic : .hidden, for: .windowToolbar)
            #endif
        }
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle where session.isMissingCredentials:
            missingKeyView
        case .idle:
            ContentUnavailableView(
                "Search for Images",
                systemImage: "photo.on.rectangle.angled",
                description: Text("Enter a search term to build a slideshow from \(session.providerKind.displayName) image results.")
            )
        case .searching:
            ProgressView("Searching \(session.providerKind.displayName)…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed where session.isMissingCredentials:
            missingKeyView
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

    /// First-run screen: searching needs a key, so say where to get one and
    /// how to enter it instead of failing on the first search.
    private var missingKeyView: some View {
        ContentUnavailableView {
            Label("Add Your Search Key", systemImage: "key")
        } description: {
            if session.providerKind.usesSerpApi {
                Text("Glimpse searches Google Images and Bing Images through SerpApi. Create a SerpApi account (there is a free plan), copy your API key and paste it in Settings. It is stored in the Keychain on this device.")
            } else {
                Text("Google CSE (legacy) needs a Custom Search API key and search engine ID. Add them in Settings, or pick Google or Bing to search through SerpApi.")
            }
        } actions: {
            #if os(macOS)
            SettingsLink {
                Text("Open Settings")
            }
            .buttonStyle(.borderedProminent)
            #else
            Button("Open Settings") { showingSettings = true }
                .buttonStyle(.borderedProminent)
            #endif
            if session.providerKind.usesSerpApi {
                Link("Get a Key at serpapi.com", destination: AppLinks.serpApiKey)
            }
        }
    }

    private var resultsGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Array(session.results.enumerated()), id: \.element.id) { index, image in
                    Button {
                        slideshow = SlideshowRequest(startIndex: index)
                    } label: {
                        ThumbnailView(image: image)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            slideshow = SlideshowRequest(startIndex: index)
                        } label: {
                            Label("Play from Here", systemImage: "play.rectangle")
                        }
                        Divider()
                        ImageActionsMenu(image: image) { saveRequest = $0 }
                    }
                }
            }
            .padding()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            SearchField(model: model, session: session, isFocused: $searchFocused)
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                slideshow = SlideshowRequest(startIndex: 0)
            } label: {
                Label("Play Slideshow", systemImage: "play.rectangle")
            }
            .disabled(session.results.isEmpty || session.phase != .loaded)
        }
        ToolbarItem {
            Picker("Search Provider", selection: $session.providerKind) {
                ForEach(AppModel.availableProviders) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.menu)
        }
        ToolbarItem {
            Button {
                tabs.newTab()
            } label: {
                Label("New Tab", systemImage: "plus.square.on.square")
            }
            .help("New Tab")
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
        SlideshowView(model: model, images: session.results, startIndex: request.startIndex) {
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
