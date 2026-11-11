import Foundation
import Observation
import GlimpseCore

/// App-wide state: the current search, its results and the user's settings.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case idle
        case searching
        case loaded
        case failed(String)
    }

    var query = ""
    private(set) var results: [ImageResult] = []
    private(set) var phase: Phase = .idle

    // MARK: Settings (persisted)

    var providerKind: SearchProviderKind {
        didSet { defaults.set(providerKind.rawValue, forKey: Keys.provider) }
    }
    var resultCount: Int {
        didSet { defaults.set(resultCount, forKey: Keys.resultCount) }
    }
    var safeSearch: Bool {
        didSet { defaults.set(safeSearch, forKey: Keys.safeSearch) }
    }
    var slideInterval: TimeInterval {
        didSet { defaults.set(slideInterval, forKey: Keys.slideInterval) }
    }
    /// API keys are stored in the Keychain, never in UserDefaults.
    var credentials: SearchCredentials {
        didSet {
            keychain.set(credentials.googleAPIKey, for: Keys.googleAPIKey)
            keychain.set(credentials.googleSearchEngineID, for: Keys.googleSearchEngineID)
            keychain.set(credentials.bingSubscriptionKey, for: Keys.bingSubscriptionKey)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let keychain: KeychainStore
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, keychain: KeychainStore = KeychainStore(service: "Glimpse")) {
        self.defaults = defaults
        self.keychain = keychain
        providerKind = defaults.string(forKey: Keys.provider).flatMap(SearchProviderKind.init(rawValue:)) ?? .google
        resultCount = defaults.object(forKey: Keys.resultCount) as? Int ?? 30
        safeSearch = defaults.object(forKey: Keys.safeSearch) as? Bool ?? true
        slideInterval = defaults.object(forKey: Keys.slideInterval) as? TimeInterval ?? 5
        credentials = SearchCredentials(
            googleAPIKey: keychain.string(for: Keys.googleAPIKey) ?? "",
            googleSearchEngineID: keychain.string(for: Keys.googleSearchEngineID) ?? "",
            bingSubscriptionKey: keychain.string(for: Keys.bingSubscriptionKey) ?? ""
        )
    }

    /// Runs a search with the selected provider, cancelling any search in flight.
    func search() {
        searchTask?.cancel()

        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            phase = .idle
            return
        }

        let provider = providerKind.makeProvider(credentials: credentials, safeSearch: safeSearch)
        let count = resultCount
        phase = .searching

        searchTask = Task {
            do {
                let images = try await provider.search(query: query, count: count)
                guard !Task.isCancelled else { return }
                results = images
                phase = images.isEmpty ? .failed("No images found for “\(query)”.") : .loaded
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private enum Keys {
        static let provider = "searchProvider"
        static let resultCount = "resultCount"
        static let safeSearch = "safeSearch"
        static let slideInterval = "slideInterval"
        static let googleAPIKey = "googleAPIKey"
        static let googleSearchEngineID = "googleSearchEngineID"
        static let bingSubscriptionKey = "bingSubscriptionKey"
    }
}
