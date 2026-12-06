import Foundation
import Observation
import GlimpseCore

/// One tab's search: its text, engine, results and progress. Tabs never
/// share one, so a search in one tab leaves every other tab alone. Settings,
/// keys and history stay app-wide in `AppModel`.
@MainActor
@Observable
final class SearchSession: Identifiable {
    enum Phase: Equatable {
        case idle
        case searching
        case loaded
        case failed(String)
    }

    let id = UUID()
    var query = ""
    private(set) var results: [ImageResult] = []
    private(set) var phase: Phase = .idle
    /// The query of the last search run in this tab, shown as its title.
    private(set) var searchedQuery = ""

    /// This tab's engine. Picking another one shows the same search on it,
    /// in this tab only, and makes it the engine new tabs start on.
    var providerKind: SearchProviderKind {
        didSet {
            guard providerKind != oldValue else { return }
            app.lastProviderKind = providerKind
            if hasSearched, !isRestoringHistoryEntry { search() }
        }
    }

    /// Bumped by the Find Images command to focus this tab's search field.
    var focusSearchRequests = 0

    @ObservationIgnored let app: AppModel
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    /// Set while a history entry switches the provider, so the provider's
    /// didSet does not run the search a second time.
    @ObservationIgnored private var isRestoringHistoryEntry = false

    init(app: AppModel) {
        self.app = app
        providerKind = app.lastProviderKind
    }

    /// The tab's label: its last search, or "New Tab" before the first one.
    var title: String { searchedQuery.isEmpty ? "New Tab" : searchedQuery }

    /// True once a search has been run, so there is something to refresh.
    var hasSearched: Bool { phase != .idle }

    /// True when this tab's engine has no key yet, so searching cannot work.
    var isMissingCredentials: Bool { app.isMissingCredentials(for: providerKind) }

    /// Runs a search with this tab's provider, cancelling any search in flight.
    func search() {
        searchTask?.cancel()

        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            phase = .idle
            return
        }

        let provider = providerKind.makeProvider(credentials: app.credentials, safeSearch: app.safeSearch)
        let count = app.resultCount
        let kind = providerKind
        let startedPrivate = app.isIncognito
        searchedQuery = query
        phase = .searching

        searchTask = Task {
            do {
                let images = try await provider.search(query: query, count: count)
                guard !Task.isCancelled else { return }
                results = images
                phase = images.isEmpty ? .failed("No images found for “\(query)”.") : .loaded
                // Only searches that found something are worth offering again.
                // Neither a search started in Incognito nor one that finishes
                // after Incognito was turned on is recorded.
                if !images.isEmpty, !startedPrivate {
                    app.recordSearch(query: query, provider: kind)
                }
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Runs a remembered search, in this tab, on the engine it last used.
    func runHistoryEntry(_ entry: SearchHistoryEntry) {
        query = entry.query
        isRestoringHistoryEntry = true
        providerKind = AppModel.supportedProvider(entry.provider)
        isRestoringHistoryEntry = false
        search()
    }

    /// Stops a search in flight, for a tab being closed.
    func cancel() {
        searchTask?.cancel()
        searchTask = nil
    }
}
