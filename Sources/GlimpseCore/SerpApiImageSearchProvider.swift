import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Image search backed by SerpApi (https://serpapi.com), which returns the
/// results of Google Images or Bing Images as JSON. One API key covers both
/// engines; every request made here uses one search credit.
public struct SerpApiImageSearchProvider: ImageSearchProvider {
    public enum Engine: String, Sendable {
        case googleImages = "google_images"
        case bingImages = "bing_images"

        var displayName: String {
            switch self {
            case .googleImages: return "Google"
            case .bingImages: return "Bing"
            }
        }
    }

    public static let defaultEndpoint = URL(string: "https://serpapi.com/search.json")!
    /// Bing's `count` is a hint; this is the most it is asked for at once.
    static let bingPageSize = 150
    /// Upper bound on requests per search, so an engine that keeps returning
    /// short pages cannot burn through the account's credits.
    /// Twelve covers 1,000 results on either engine (about 10 Google pages or 7 Bing pages).
    static let maxRequests = 12

    public var name: String { engine.displayName }
    public let apiKey: String
    public let engine: Engine
    public let safeSearch: SafeSearch
    public let endpoint: URL
    private let client: HTTPClient

    public init(
        apiKey: String,
        engine: Engine,
        safeSearch: SafeSearch = .off,
        endpoint: URL = SerpApiImageSearchProvider.defaultEndpoint,
        client: HTTPClient = URLSessionHTTPClient()
    ) {
        self.apiKey = apiKey
        self.engine = engine
        self.safeSearch = safeSearch
        self.endpoint = endpoint
        self.client = client
    }

    public func search(query: String, count: Int) async throws -> [ImageResult] {
        let query = query.trimmedQuery
        guard !query.isEmpty else { throw ImageSearchError.emptyQuery }
        guard !apiKey.isEmpty else { throw ImageSearchError.missingCredentials(provider: "SerpApi") }

        let wanted = max(count, 0)
        var results: [ImageResult] = []
        var seen = Set<URL>()
        var page = 0
        var offset = 0

        while results.count < wanted, page < Self.maxRequests {
            let request = try makeRequest(query: query, page: page, offset: offset, remaining: wanted - results.count)
            let response = try await client.fetchJSON(SerpApiResponse.self, for: request)
            let items = response.imagesResults ?? []

            let before = results.count
            for item in items {
                guard let result = item.imageResult(for: engine), seen.insert(result.imageURL).inserted else { continue }
                results.append(result)
            }
            // An empty page, or one that only repeats earlier images, is the end.
            if results.count == before { break }
            page += 1
            offset += items.count
        }

        return Array(results.prefix(wanted))
    }

    /// - Parameters:
    ///   - page: zero-based page (Google Images pages hold 100 images).
    ///   - offset: results already received (Bing Images pages by offset).
    func makeRequest(query: String, page: Int, offset: Int, remaining: Int) throws -> URLRequest {
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw ImageSearchError.invalidRequest
        }
        var items = [
            URLQueryItem(name: "engine", value: engine.rawValue),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "api_key", value: apiKey),
        ]
        switch engine {
        case .googleImages:
            // Google Images only knows "active" and "off".
            items.append(URLQueryItem(name: "safe", value: safeSearch == .off ? "off" : "active"))
            items.append(URLQueryItem(name: "ijn", value: String(page)))
        case .bingImages:
            items.append(URLQueryItem(name: "safeSearch", value: safeSearch.rawValue))
            items.append(URLQueryItem(name: "first", value: String(offset + 1)))
            items.append(URLQueryItem(name: "count", value: String(min(max(remaining, 1), Self.bingPageSize))))
        }
        components.queryItems = items
        guard let url = components.url else { throw ImageSearchError.invalidRequest }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

/// SerpApi answers a search without results with HTTP 200, no
/// `images_results` and an `error` note, so every field is optional.
private struct SerpApiResponse: Decodable {
    struct Item: Decodable {
        let title: String?
        let original: String?
        let thumbnail: String?
        /// Google Images: the page the image is on. Bing Images: a bing.com detail page.
        let link: String?
        /// Google Images: the site's name. Bing Images: the page the image is on.
        let source: String?
        let originalWidth: Int?
        let originalHeight: Int?

        enum CodingKeys: String, CodingKey {
            case title, original, thumbnail, link, source
            case originalWidth = "original_width"
            case originalHeight = "original_height"
        }

        /// Lenient: one oddly typed field must not discard the whole page.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            func string(_ key: CodingKeys) -> String? { try? container.decode(String.self, forKey: key) }
            title = string(.title)
            original = string(.original)
            thumbnail = string(.thumbnail)
            link = string(.link)
            source = string(.source)
            originalWidth = try? container.decode(Int.self, forKey: .originalWidth)
            originalHeight = try? container.decode(Int.self, forKey: .originalHeight)
        }

        func imageResult(for engine: SerpApiImageSearchProvider.Engine) -> ImageResult? {
            guard let imageURL = URL.secureImageURL(original) else { return nil }
            let page: URL?
            switch engine {
            case .googleImages: page = URL.webPageURL(link)
            case .bingImages: page = URL.webPageURL(source) ?? URL.webPageURL(link)
            }
            return ImageResult(
                title: title ?? "",
                imageURL: imageURL,
                thumbnailURL: URL.secureImageURL(thumbnail),
                sourcePageURL: page,
                width: originalWidth,
                height: originalHeight
            )
        }
    }

    let imagesResults: [Item]?

    enum CodingKeys: String, CodingKey {
        case imagesResults = "images_results"
    }
}
