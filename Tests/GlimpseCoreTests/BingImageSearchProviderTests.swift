import XCTest
@testable import GlimpseCore

final class BingImageSearchProviderTests: XCTestCase {
    private func value(_ n: Int) -> String {
        """
        {"name": "Cat \(n)", "contentUrl": "https://img.example.com/\(n).jpg",
         "thumbnailUrl": "https://tse.example.com/\(n)", "hostPageUrl": "https://example.com/\(n)", "width": 1024, "height": 768}
        """
    }

    private func page(_ range: ClosedRange<Int>, nextOffset: Int? = nil) -> String {
        let next = nextOffset.map { ", \"nextOffset\": \($0)" } ?? ""
        return "{\"value\": [\(range.map(value).joined(separator: ","))]\(next)}"
    }

    func testBuildsRequestWithSubscriptionHeaderAndParsesResults() async throws {
        let client = StubHTTPClient([.init(body: page(1...2))])
        let provider = BingImageSearchProvider(subscriptionKey: "SECRET", client: client)

        let results = try await provider.search(query: "cats", count: 2)

        XCTAssertEqual(results.map(\.title), ["Cat 1", "Cat 2"])
        XCTAssertEqual(results[0].thumbnailURL, URL(string: "https://tse.example.com/1"))
        XCTAssertEqual(results[0].sourcePageURL, URL(string: "https://example.com/1"))
        XCTAssertEqual(results[0].width, 1024)

        let request = try XCTUnwrap(client.requests.first)
        XCTAssertEqual(request.url?.host, "api.bing.microsoft.com")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Ocp-Apim-Subscription-Key"), "SECRET")
        XCTAssertNil(request.queryValue("key"), "The key must not be sent in the URL")
        XCTAssertEqual(request.queryValue("q"), "cats")
        XCTAssertEqual(request.queryValue("count"), "2")
        XCTAssertEqual(request.queryValue("offset"), "0")
        XCTAssertEqual(request.queryValue("safeSearch"), "Strict")
    }

    func testPaginatesUsingNextOffset() async throws {
        let client = StubHTTPClient([
            .init(body: page(1...2, nextOffset: 7)),
            .init(body: page(3...4, nextOffset: 9)),
        ])
        let provider = BingImageSearchProvider(subscriptionKey: "SECRET", safeSearch: false, client: client)

        let results = try await provider.search(query: "cats", count: 4)

        XCTAssertEqual(results.count, 4)
        XCTAssertEqual(client.requests.map { $0.queryValue("offset") }, ["0", "7"])
        XCTAssertEqual(client.requests.first?.queryValue("safeSearch"), "Off")
    }

    func testStopsWhenNoMoreResults() async throws {
        let client = StubHTTPClient([.init(body: page(1...2)), .init(body: "{\"value\": []}")])
        let provider = BingImageSearchProvider(subscriptionKey: "SECRET", client: client)

        let results = try await provider.search(query: "cats", count: 10)

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(client.requests.count, 2)
    }

    func testRequiresSubscriptionKey() async {
        let client = StubHTTPClient([])
        let provider = BingImageSearchProvider(subscriptionKey: "", client: client)
        await XCTAssertThrowsAsync(try await provider.search(query: "cats", count: 5), .missingCredentials(provider: "Bing"))
        XCTAssertTrue(client.requests.isEmpty)
    }

    func testProviderFactory() {
        let credentials = SearchCredentials(googleAPIKey: "g", googleSearchEngineID: "cx", bingSubscriptionKey: "b")
        XCTAssertEqual(SearchProviderKind.google.makeProvider(credentials: credentials).name, "Google")
        XCTAssertEqual(SearchProviderKind.bing.makeProvider(credentials: credentials).name, "Bing")
    }
}
