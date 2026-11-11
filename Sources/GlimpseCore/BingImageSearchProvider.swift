import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Image search backed by the Bing Image Search v7 API.
///
/// Note: Microsoft retired the public Bing Search APIs in August 2025. The
/// provider is kept for existing subscriptions and for compatible endpoints;
/// pass a custom `endpoint` if your service lives elsewhere.
public struct BingImageSearchProvider: ImageSearchProvider {
    public static let defaultEndpoint = URL(string: "https://api.bing.microsoft.com/v7.0/images/search")!
    /// The API returns at most 150 results per request.
    static let pageSize = 150

    public let name = "Bing"
    public let subscriptionKey: String
    public let endpoint: URL
    public let safeSearch: Bool
    private let client: HTTPClient

    public init(
        subscriptionKey: String,
        endpoint: URL = BingImageSearchProvider.defaultEndpoint,
        safeSearch: Bool = true,
        client: HTTPClient = URLSessionHTTPClient()
    ) {
        self.subscriptionKey = subscriptionKey
        self.endpoint = endpoint
        self.safeSearch = safeSearch
        self.client = client
    }

    public func search(query: String, count: Int) async throws -> [ImageResult] {
        let query = query.trimmedQuery
        guard !query.isEmpty else { throw ImageSearchError.emptyQuery }
        guard !subscriptionKey.isEmpty else {
            throw ImageSearchError.missingCredentials(provider: name)
        }

        let wanted = max(count, 1)
        var results: [ImageResult] = []
        var seen = Set<URL>()
        var offset = 0

        while results.count < wanted {
            let pageCount = min(Self.pageSize, wanted - results.count)
            let request = try makeRequest(query: query, count: pageCount, offset: offset)
            let response = try await client.fetchJSON(BingResponse.self, for: request)
            let values = response.value ?? []

            for value in values {
                guard let result = value.imageResult, seen.insert(result.imageURL).inserted else { continue }
                results.append(result)
            }
            let nextOffset = response.nextOffset ?? (offset + values.count)
            if values.isEmpty || nextOffset <= offset { break }
            offset = nextOffset
        }

        return Array(results.prefix(wanted))
    }

    func makeRequest(query: String, count: Int, offset: Int) throws -> URLRequest {
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw ImageSearchError.invalidRequest
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "count", value: String(count)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "safeSearch", value: safeSearch ? "Strict" : "Off"),
        ]
        guard let url = components.url else { throw ImageSearchError.invalidRequest }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(subscriptionKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

private struct BingResponse: Decodable {
    struct Value: Decodable {
        let name: String?
        let contentUrl: String?
        let thumbnailUrl: String?
        let hostPageUrl: String?
        let width: Int?
        let height: Int?

        var imageResult: ImageResult? {
            guard let imageURL = URL.secureImageURL(contentUrl) else { return nil }
            return ImageResult(
                title: name ?? "",
                imageURL: imageURL,
                thumbnailURL: URL.secureImageURL(thumbnailUrl),
                sourcePageURL: hostPageUrl.flatMap(URL.init(string:)),
                width: width,
                height: height
            )
        }
    }

    let value: [Value]?
    let nextOffset: Int?
}
