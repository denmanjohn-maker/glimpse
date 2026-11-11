import Foundation

/// Abstraction over a web image search backend.
public protocol ImageSearchProvider: Sendable {
    /// Display name of the provider.
    var name: String { get }

    /// Searches for images matching `query`, returning at most `count` results.
    func search(query: String, count: Int) async throws -> [ImageResult]
}

public enum ImageSearchError: Error, Equatable, LocalizedError {
    case emptyQuery
    case missingCredentials(provider: String)
    case invalidRequest
    /// A non-2xx response, with the service's own explanation when it sent one.
    case httpStatus(Int, message: String? = nil)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "Please enter a search term."
        case .missingCredentials(let provider):
            return "\(provider) credentials are missing. Add them in Settings."
        case .invalidRequest:
            return "Could not build the search request."
        case .httpStatus(let code, let message):
            if let message, !message.isEmpty {
                return "The search service refused the request (HTTP \(code)): \(message)"
            }
            return "The search service returned HTTP status \(code)."
        case .invalidResponse:
            return "The search service returned an unexpected response."
        }
    }
}

/// How much the search engine filters adult content out of the results.
public enum SafeSearch: String, CaseIterable, Codable, Identifiable, Sendable {
    /// No filtering: adult images are included.
    case off
    /// The engine's default filtering. Engines without a middle level treat it as `strict`.
    case moderate
    case strict

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .moderate: return "Moderate"
        case .strict: return "Strict"
        }
    }
}

/// The search backends supported out of the box.
public enum SearchProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Google Images results through SerpApi.
    case google
    /// Bing Images results through SerpApi.
    case bing
    /// Google's own Custom Search JSON API. Closed to new customers and
    /// discontinued on January 1, 2027; kept for existing keys.
    case googleCustomSearch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .google: return "Google"
        case .bing: return "Bing"
        case .googleCustomSearch: return "Google CSE (legacy)"
        }
    }

    /// Whether this backend is reached with the SerpApi key.
    public var usesSerpApi: Bool { self != .googleCustomSearch }
}

/// Credentials needed to talk to the supported providers.
public struct SearchCredentials: Equatable, Sendable {
    public var serpApiKey: String
    public var googleAPIKey: String
    public var googleSearchEngineID: String

    public init(serpApiKey: String = "", googleAPIKey: String = "", googleSearchEngineID: String = "") {
        self.serpApiKey = serpApiKey
        self.googleAPIKey = googleAPIKey
        self.googleSearchEngineID = googleSearchEngineID
    }
}

extension SearchProviderKind {
    /// Creates a provider for this kind using the given credentials.
    public func makeProvider(
        credentials: SearchCredentials,
        safeSearch: SafeSearch = .off,
        client: HTTPClient = URLSessionHTTPClient()
    ) -> ImageSearchProvider {
        switch self {
        case .google:
            return SerpApiImageSearchProvider(
                apiKey: credentials.serpApiKey, engine: .googleImages, safeSearch: safeSearch, client: client
            )
        case .bing:
            return SerpApiImageSearchProvider(
                apiKey: credentials.serpApiKey, engine: .bingImages, safeSearch: safeSearch, client: client
            )
        case .googleCustomSearch:
            return GoogleImageSearchProvider(
                apiKey: credentials.googleAPIKey,
                searchEngineID: credentials.googleSearchEngineID,
                safeSearch: safeSearch,
                client: client
            )
        }
    }
}

extension URL {
    /// Slideshow images are loaded directly by the app, so only HTTPS URLs are
    /// accepted to stay compatible with App Transport Security.
    static func secureImageURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme?.lowercased() == "https", url.host != nil else {
            return nil
        }
        return url
    }

    /// A web page link worth offering to open in the browser.
    static func webPageURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host != nil else {
            return nil
        }
        return url
    }
}

extension String {
    var trimmedQuery: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
