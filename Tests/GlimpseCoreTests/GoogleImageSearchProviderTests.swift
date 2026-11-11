import XCTest
@testable import GlimpseCore

final class GoogleImageSearchProviderTests: XCTestCase {
    private func item(_ n: Int, scheme: String = "https") -> String {
        """
        {"title": "Cat \(n)", "link": "\(scheme)://img.example.com/\(n).jpg",
         "image": {"contextLink": "https://example.com/\(n)", "thumbnailLink": "https://thumb.example.com/\(n).jpg", "width": 800, "height": 600}}
        """
    }

    private func page(_ range: ClosedRange<Int>) -> String {
        "{\"items\": [\(range.map { item($0) }.joined(separator: ","))]}"
    }

    func testBuildsImageSearchRequestAndParsesResults() async throws {
        let client = StubHTTPClient([.init(body: page(1...3))])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "  cats  ", count: 3)

        XCTAssertEqual(results.count, 3)
        XCTAssertEqual(results[0], ImageResult(
            title: "Cat 1",
            imageURL: URL(string: "https://img.example.com/1.jpg")!,
            thumbnailURL: URL(string: "https://thumb.example.com/1.jpg")!,
            sourcePageURL: URL(string: "https://example.com/1")!,
            width: 800,
            height: 600
        ))

        let request = try XCTUnwrap(client.requests.first)
        XCTAssertEqual(request.url?.host, "www.googleapis.com")
        XCTAssertEqual(request.queryValue("q"), "cats")
        XCTAssertEqual(request.queryValue("key"), "KEY")
        XCTAssertEqual(request.queryValue("cx"), "CX")
        XCTAssertEqual(request.queryValue("searchType"), "image")
        XCTAssertEqual(request.queryValue("num"), "3")
        XCTAssertEqual(request.queryValue("start"), "1")
        XCTAssertEqual(request.queryValue("imgSize"), "large")
        XCTAssertEqual(request.queryValue("safe"), "off")
    }

    func testMapsSafeSearchLevels() throws {
        func safe(_ level: SafeSearch) throws -> String? {
            try GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", safeSearch: level, client: StubHTTPClient([]))
                .makeRequest(query: "cats", start: 1, num: 10).queryValue("safe")
        }
        XCTAssertEqual(try safe(.off), "off")
        XCTAssertEqual(try safe(.moderate), "active")
        XCTAssertEqual(try safe(.strict), "active")
    }

    func testPaginatesUntilCountReached() async throws {
        let client = StubHTTPClient([.init(body: page(1...10)), .init(body: page(11...15))])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "dogs", count: 15)

        XCTAssertEqual(results.count, 15)
        XCTAssertEqual(client.requests.map { $0.queryValue("start") }, ["1", "11"])
        XCTAssertEqual(client.requests.map { $0.queryValue("num") }, ["10", "5"])
    }

    func testNeverRequestsBeyondAPILimit() async throws {
        let pages = stride(from: 1, through: 91, by: 10).map { StubHTTPClient.Response(body: page($0...min($0 + 9, 99))) }
        let client = StubHTTPClient(pages)
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "cats", count: 500)

        XCTAssertEqual(results.count, 99)
        for request in client.requests {
            let start = Int(request.queryValue("start")!)!
            let num = Int(request.queryValue("num")!)!
            XCTAssertLessThanOrEqual(start + num, 100)
        }
        XCTAssertEqual(client.requests.last?.queryValue("num"), "9")
    }

    func testStopsWhenPageIsShort() async throws {
        let client = StubHTTPClient([.init(body: page(1...4))])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "rare thing", count: 20)

        XCTAssertEqual(results.count, 4)
        XCTAssertEqual(client.requests.count, 1)
    }

    func testHandlesNoItems() async throws {
        let client = StubHTTPClient([.init(body: "{}")])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "nothing", count: 10)
        XCTAssertTrue(results.isEmpty)
    }

    func testDropsInsecureAndDuplicateImages() async throws {
        let body = "{\"items\": [\(item(1)), \(item(2, scheme: "http")), \(item(1))]}"
        let client = StubHTTPClient([.init(body: body), .init(body: "{}")])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)

        let results = try await provider.search(query: "cats", count: 3)
        XCTAssertEqual(results.map(\.title), ["Cat 1"])
        XCTAssertEqual(client.requests.map { $0.queryValue("start") }, ["1", "4"])
    }

    func testValidatesInputBeforeNetworking() async {
        let client = StubHTTPClient([])
        await XCTAssertThrowsAsync(
            try await GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client).search(query: "   ", count: 5),
            ImageSearchError.emptyQuery
        )
        await XCTAssertThrowsAsync(
            try await GoogleImageSearchProvider(apiKey: "", searchEngineID: "CX", client: client).search(query: "cats", count: 5),
            ImageSearchError.missingCredentials(provider: "Google Custom Search")
        )
        XCTAssertTrue(client.requests.isEmpty)
    }

    func testMapsHTTPErrors() async {
        let client = StubHTTPClient([.init(statusCode: 403, body: "{}")])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)
        await XCTAssertThrowsAsync(try await provider.search(query: "cats", count: 5), ImageSearchError.httpStatus(403))
    }

    func testSurfacesTheServiceErrorMessage() async {
        let body = "{\"error\": {\"code\": 429, \"message\": \"Quota exceeded for quota metric 'Queries'\"}}"
        let client = StubHTTPClient([.init(statusCode: 429, body: body)])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)
        let expected = ImageSearchError.httpStatus(429, message: "Quota exceeded for quota metric 'Queries'")
        await XCTAssertThrowsAsync(try await provider.search(query: "cats", count: 5), expected)
        XCTAssertEqual(
            expected.errorDescription,
            "The search service refused the request (HTTP 429): Quota exceeded for quota metric 'Queries'"
        )
    }

    func testMapsMalformedJSON() async {
        let client = StubHTTPClient([.init(body: "not json")])
        let provider = GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX", client: client)
        await XCTAssertThrowsAsync(try await provider.search(query: "cats", count: 5), ImageSearchError.invalidResponse)
    }
}

func XCTAssertThrowsAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    _ expected: ImageSearchError,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected \(expected) to be thrown", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? ImageSearchError, expected, file: file, line: line)
    }
}
