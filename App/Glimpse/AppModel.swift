import Foundation
import Observation
import GlimpseCore

/// App-wide state: the user's settings, keys and search history. Each tab
/// runs its own search in a `SearchSession`.
@MainActor
@Observable
final class AppModel {
    // MARK: Settings (persisted)

    /// The engine new tabs start on: the one picked last, in any tab or in
    /// Settings. Each tab then keeps its own (`SearchSession.providerKind`).
    var lastProviderKind: SearchProviderKind {
        didSet { defaults.set(lastProviderKind.rawValue, forKey: Keys.provider) }
    }

    // MARK: History and Incognito (persisted)

    /// Past searches, newest first. Not recorded while `isIncognito` is on.
    private(set) var history: SearchHistory {
        didSet { saveHistory() }
    }
    var historyLimit: Int {
        get { history.limit }
        set { history.limit = newValue }
    }
    /// While on, searches are not added to the history and the history is not
    /// shown. Stays on across launches until turned off. Responses are only
    /// ever cached in memory (see `GlimpseApp.init`); that cache is emptied
    /// when Incognito is turned off.
    var isIncognito: Bool {
        didSet {
            defaults.set(isIncognito, forKey: Keys.incognito)
            if oldValue, !isIncognito { Self.purgeNetworkCache() }
        }
    }
    var resultCount: Int {
        didSet { defaults.set(resultCount, forKey: Keys.resultCount) }
    }
    /// Passed straight to the search engine. On the Mac it is Off by default,
    /// so nothing is filtered; on iPad it starts at Strict, and Settings asks
    /// for an 18+ confirmation before turning it off.
    var safeSearch: SafeSearch {
        didSet { defaults.set(safeSearch.rawValue, forKey: Keys.safeSearch) }
    }
    var slideInterval: TimeInterval {
        didSet { defaults.set(slideInterval, forKey: Keys.slideInterval) }
    }
    var shuffleSlides: Bool {
        didSet { defaults.set(shuffleSlides, forKey: Keys.shuffleSlides) }
    }
    var loopSlides: Bool {
        didSet { defaults.set(loopSlides, forKey: Keys.loopSlides) }
    }
    var transition: SlideTransition {
        didSet {
            defaults.set(transition.rawValue, forKey: Keys.transition)
            activeTransition = transition.resolved()
        }
    }

    // MARK: Slideshow state shared with a second display

    /// The effect for the next slide change. Differs from `transition` only
    /// for `.random`, where it is re-picked after every slide.
    var activeTransition: SlideTransition = .fade
    /// The slide a running slideshow is on, mirrored by `ExternalDisplayView`.
    var externalSlide: ImageResult?
    /// Name of the second display currently showing the slideshow, if any.
    var externalDisplayName: String?
    /// The display last chosen on the Mac, used again for the next slideshow.
    /// The ID identifies it while it stays connected (two monitors of one
    /// model share a name); the name finds it again after a reconnect, when
    /// an AirPlay display can come back under a new ID.
    var preferredExternalDisplayID: UInt32?
    var preferredExternalDisplay: String?
    /// The slideshow that currently feeds the second display. Windows share
    /// this model, so only the owner may update or clear the output.
    var externalOwner: UUID?
    /// Bumped when displays are connected or removed, so menus listing them refresh.
    var displayChanges = 0

    /// The engines offered in pickers. The iPad build leaves out Google CSE
    /// (legacy): Google switches that API off on January 1, 2027, and new
    /// customers cannot get a key.
    static var availableProviders: [SearchProviderKind] {
        #if os(iOS)
        SearchProviderKind.allCases.filter { $0 != .googleCustomSearch }
        #else
        SearchProviderKind.allCases
        #endif
    }

    /// `kind`, or Google when this platform does not offer `kind`.
    static func supportedProvider(_ kind: SearchProviderKind) -> SearchProviderKind {
        availableProviders.contains(kind) ? kind : .google
    }

    /// SafeSearch for people who have never chosen a level.
    static var defaultSafeSearch: SafeSearch {
        #if os(iOS)
        .strict
        #else
        .off
        #endif
    }

    /// True when `kind` has no key yet, so searching with it cannot work.
    func isMissingCredentials(for kind: SearchProviderKind) -> Bool {
        if kind.usesSerpApi {
            return credentials.serpApiKey.trimmedForKey.isEmpty
        }
        return credentials.googleAPIKey.trimmedForKey.isEmpty
            || credentials.googleSearchEngineID.trimmedForKey.isEmpty
    }

    /// Seconds per image offered in menus.
    static let intervalPresets: [TimeInterval] = [2, 3, 5, 8, 10, 15, 20, 30, 45, 60]
    static let intervalRange = Slideshow.minimumInterval...Slideshow.maximumInterval
    /// The presets, plus the current value when it lies between two of them.
    var intervalChoices: [TimeInterval] {
        Self.intervalPresets.contains(slideInterval)
            ? Self.intervalPresets
            : (Self.intervalPresets + [slideInterval]).sorted()
    }
    /// API keys are stored in the Keychain, never in UserDefaults.
    var credentials: SearchCredentials {
        didSet {
            // The fields are bound to text fields: only write the one being typed in.
            if credentials.serpApiKey != oldValue.serpApiKey {
                keychain.set(credentials.serpApiKey, for: Keys.serpApiKey)
            }
            if credentials.googleAPIKey != oldValue.googleAPIKey {
                keychain.set(credentials.googleAPIKey, for: Keys.googleAPIKey)
            }
            if credentials.googleSearchEngineID != oldValue.googleSearchEngineID {
                keychain.set(credentials.googleSearchEngineID, for: Keys.googleSearchEngineID)
            }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let keychain: KeychainStore

    /// The one model every window, and the second display, shares.
    static let shared = AppModel()

    init(defaults: UserDefaults = .standard, keychain: KeychainStore = KeychainStore(service: "Glimpse")) {
        self.defaults = defaults
        self.keychain = keychain
        lastProviderKind = Self.supportedProvider(
            defaults.string(forKey: Keys.provider).flatMap(SearchProviderKind.init(rawValue:)) ?? .google
        )
        resultCount = min(max(defaults.object(forKey: Keys.resultCount) as? Int ?? 100, 10), 1000)
        safeSearch = defaults.string(forKey: Keys.safeSearch).flatMap(SafeSearch.init(rawValue:)) ?? Self.defaultSafeSearch
        slideInterval = defaults.object(forKey: Keys.slideInterval) as? TimeInterval ?? 5
        shuffleSlides = defaults.object(forKey: Keys.shuffleSlides) as? Bool ?? false
        loopSlides = defaults.object(forKey: Keys.loopSlides) as? Bool ?? true
        let transition = defaults.string(forKey: Keys.transition).flatMap(SlideTransition.init(rawValue:)) ?? .fade
        self.transition = transition
        activeTransition = transition.resolved()
        history = defaults.data(forKey: Keys.searchHistory)
            .flatMap { try? JSONDecoder().decode(SearchHistory.self, from: $0) }
            ?? SearchHistory()
        isIncognito = defaults.bool(forKey: Keys.incognito)
        credentials = SearchCredentials(
            serpApiKey: keychain.string(for: Keys.serpApiKey) ?? "",
            googleAPIKey: keychain.string(for: Keys.googleAPIKey) ?? "",
            googleSearchEngineID: keychain.string(for: Keys.googleSearchEngineID) ?? ""
        )
    }

    /// Adds a finished search to the history, unless Incognito is on.
    func recordSearch(query: String, provider: SearchProviderKind) {
        guard !isIncognito else { return }
        history.record(query: query, provider: provider)
    }

    func togglePin(_ entry: SearchHistoryEntry) {
        history.togglePin(entry.id)
    }

    func removeFromHistory(_ entry: SearchHistoryEntry) {
        history.remove(entry.id)
    }

    func clearHistory(keepPinned: Bool) {
        history.clear(keepPinned: keepPinned)
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Keys.searchHistory)
        }
    }

    /// Thumbnails (`AsyncImage`) and search requests go through the shared,
    /// memory-only URL cache.
    private static func purgeNetworkCache() {
        URLCache.shared.removeAllCachedResponses()
    }

    private enum Keys {
        static let provider = "searchProvider"
        static let resultCount = "resultCount"
        /// Not "safeSearch": that key held a Bool in 0.1.0 development builds.
        static let safeSearch = "safeSearchLevel"
        static let slideInterval = "slideInterval"
        static let shuffleSlides = "shuffleSlides"
        static let loopSlides = "loopSlides"
        static let transition = "slideTransition"
        static let searchHistory = "searchHistory"
        static let incognito = "incognito"
        static let serpApiKey = "serpApiKey"
        static let googleAPIKey = "googleAPIKey"
        static let googleSearchEngineID = "googleSearchEngineID"
    }
}

private extension String {
    var trimmedForKey: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
