import Foundation

/// Abstraction over a web image search backend (Google, Bing, ...).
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
    case httpStatus(Int)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "Please enter a search term."
        case .missingCredentials(let provider):
            return "\(provider) credentials are missing. Add them in Settings."
        case .invalidRequest:
            return "Could not build the search request."
        case .httpStatus(let code):
            return "The search service returned HTTP status \(code)."
        case .invalidResponse:
            return "The search service returned an unexpected response."
        }
    }
}

/// The search backends supported out of the box.
public enum SearchProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case google
    case bing

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .google: return "Google"
        case .bing: return "Bing"
        }
    }
}

/// Credentials needed to talk to the supported providers.
public struct SearchCredentials: Equatable, Sendable {
    public var googleAPIKey: String
    public var googleSearchEngineID: String
    public var bingSubscriptionKey: String

    public init(googleAPIKey: String = "", googleSearchEngineID: String = "", bingSubscriptionKey: String = "") {
        self.googleAPIKey = googleAPIKey
        self.googleSearchEngineID = googleSearchEngineID
        self.bingSubscriptionKey = bingSubscriptionKey
    }
}

extension SearchProviderKind {
    /// Creates a provider for this kind using the given credentials.
    public func makeProvider(
        credentials: SearchCredentials,
        safeSearch: Bool = true,
        client: HTTPClient = URLSessionHTTPClient()
    ) -> ImageSearchProvider {
        switch self {
        case .google:
            return GoogleImageSearchProvider(
                apiKey: credentials.googleAPIKey,
                searchEngineID: credentials.googleSearchEngineID,
                safeSearch: safeSearch,
                client: client
            )
        case .bing:
            return BingImageSearchProvider(
                subscriptionKey: credentials.bingSubscriptionKey,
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
}

extension String {
    var trimmedQuery: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
