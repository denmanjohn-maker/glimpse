import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Image search backed by the Google Custom Search JSON API.
///
/// Legacy: Google closed this API to new customers and discontinues it on
/// January 1, 2027. Prefer `SerpApiImageSearchProvider`.
///
/// Requires an API key and a Programmable Search Engine ID (`cx`) with
/// image search enabled. See https://developers.google.com/custom-search/v1/overview
public struct GoogleImageSearchProvider: ImageSearchProvider {
    public static let endpoint = URL(string: "https://www.googleapis.com/customsearch/v1")!
    /// The API returns at most 10 results per request.
    static let pageSize = 10
    /// The API rejects requests where `start + num` exceeds 100.
    static let maxResults = 100

    public let name = "Google Custom Search"
    public let apiKey: String
    public let searchEngineID: String
    public let safeSearch: SafeSearch
    private let client: HTTPClient

    public init(apiKey: String, searchEngineID: String, safeSearch: SafeSearch = .off, client: HTTPClient = URLSessionHTTPClient()) {
        self.apiKey = apiKey
        self.searchEngineID = searchEngineID
        self.safeSearch = safeSearch
        self.client = client
    }

    public func search(query: String, count: Int) async throws -> [ImageResult] {
        let query = query.trimmedQuery
        guard !query.isEmpty else { throw ImageSearchError.emptyQuery }
        guard !apiKey.isEmpty, !searchEngineID.isEmpty else {
            throw ImageSearchError.missingCredentials(provider: name)
        }

        let wanted = min(max(count, 0), Self.maxResults)
        var results: [ImageResult] = []
        var seen = Set<URL>()
        var start = 1

        while results.count < wanted, start < Self.maxResults {
            let num = min(Self.pageSize, wanted - results.count, Self.maxResults - start)
            let request = try makeRequest(query: query, start: start, num: num)
            let response = try await client.fetchJSON(GoogleResponse.self, for: request)
            let items = response.items ?? []

            for item in items {
                guard let result = item.imageResult, seen.insert(result.imageURL).inserted else { continue }
                results.append(result)
            }
            if items.count < num { break }
            start += num
        }

        return Array(results.prefix(wanted))
    }

    func makeRequest(query: String, start: Int, num: Int) throws -> URLRequest {
        guard var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false) else {
            throw ImageSearchError.invalidRequest
        }
        components.queryItems = [
            URLQueryItem(name: "key", value: apiKey),
            URLQueryItem(name: "cx", value: searchEngineID),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "searchType", value: "image"),
            // Slides fill the screen, so skip icon and thumbnail sized images.
            URLQueryItem(name: "imgSize", value: "large"),
            URLQueryItem(name: "num", value: String(num)),
            URLQueryItem(name: "start", value: String(start)),
            // The API only knows "active" and "off".
            URLQueryItem(name: "safe", value: safeSearch == .off ? "off" : "active"),
        ]
        guard let url = components.url else { throw ImageSearchError.invalidRequest }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

private struct GoogleResponse: Decodable {
    struct Item: Decodable {
        struct Image: Decodable {
            let contextLink: String?
            let thumbnailLink: String?
            let width: Int?
            let height: Int?
        }

        let title: String?
        let link: String?
        let image: Image?

        var imageResult: ImageResult? {
            guard let imageURL = URL.secureImageURL(link) else { return nil }
            return ImageResult(
                title: title ?? "",
                imageURL: imageURL,
                thumbnailURL: URL.secureImageURL(image?.thumbnailLink),
                sourcePageURL: URL.webPageURL(image?.contextLink),
                width: image?.width,
                height: image?.height
            )
        }
    }

    let items: [Item]?
}
