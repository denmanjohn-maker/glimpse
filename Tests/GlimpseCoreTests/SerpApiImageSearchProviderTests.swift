import XCTest
@testable import GlimpseCore

final class SerpApiImageSearchProviderTests: XCTestCase {
    private func googleItem(_ n: Int, scheme: String = "https") -> String {
        """
        {"position": \(n), "title": "Cat \(n)", "source": "Example", "link": "https://example.com/\(n)",
         "original": "\(scheme)://img.example.com/\(n).jpg", "original_width": 1920, "original_height": 1080,
         "thumbnail": "https://thumb.example.com/\(n).jpg", "is_product": false}
        """
    }

    private func bingItem(_ n: Int) -> String {
        """
        {"position": \(n), "title": "Dog \(n)", "source": "https://example.com/\(n)",
         "link": "https://www.bing.com/images/search?id=\(n)", "size": "1024×768",
         "original": "https://img.example.com/\(n).jpg", "thumbnail": "https://tse.example.com/\(n)"}
        """
    }

    private func page(_ range: ClosedRange<Int>, _ item: (Int) -> String) -> String {
        "{\"search_metadata\": {\"status\": \"Success\"}, \"images_results\": [\(range.map(item).joined(separator: ","))]}"
    }

    private func provider(
        _ engine: SerpApiImageSearchProvider.Engine,
        safeSearch: SafeSearch = .off,
        key: String = "KEY",
        _ client: StubHTTPClient
    ) -> SerpApiImageSearchProvider {
        SerpApiImageSearchProvider(apiKey: key, engine: engine, safeSearch: safeSearch, client: client)
    }

    func testGoogleImagesRequestAndResults() async throws {
        let client = StubHTTPClient([.init(body: page(1...3) { self.googleItem($0) })])

        let results = try await provider(.googleImages, client).search(query: "  cats  ", count: 3)

        XCTAssertEqual(results.count, 3)
        XCTAssertEqual(results[0], ImageResult(
            title: "Cat 1",
            imageURL: URL(string: "https://img.example.com/1.jpg")!,
            thumbnailURL: URL(string: "https://thumb.example.com/1.jpg")!,
            sourcePageURL: URL(string: "https://example.com/1")!,
            width: 1920,
            height: 1080
        ))

        XCTAssertEqual(client.requests.count, 1)
        let request = try XCTUnwrap(client.requests.first)
        XCTAssertEqual(request.url?.host, "serpapi.com")
        XCTAssertEqual(request.url?.path, "/search.json")
        XCTAssertEqual(request.queryValue("engine"), "google_images")
        XCTAssertEqual(request.queryValue("q"), "cats")
        XCTAssertEqual(request.queryValue("api_key"), "KEY")
        XCTAssertEqual(request.queryValue("safe"), "off")
        XCTAssertEqual(request.queryValue("ijn"), "0")
    }

    func testBingImagesRequestAndResults() async throws {
        let client = StubHTTPClient([.init(body: page(1...2) { self.bingItem($0) })])

        let results = try await provider(.bingImages, client).search(query: "dogs", count: 2)

        XCTAssertEqual(results.count, 2)
        // Bing's `link` is a bing.com page; the image's own page is `source`.
        XCTAssertEqual(results[0].sourcePageURL, URL(string: "https://example.com/1"))
        XCTAssertEqual(results[0].thumbnailURL, URL(string: "https://tse.example.com/1"))
        XCTAssertNil(results[0].width)

        let request = try XCTUnwrap(client.requests.first)
        XCTAssertEqual(request.queryValue("engine"), "bing_images")
        XCTAssertEqual(request.queryValue("safeSearch"), "off")
        XCTAssertEqual(request.queryValue("first"), "1")
        XCTAssertEqual(request.queryValue("count"), "2")
        XCTAssertNil(request.queryValue("ijn"))
    }

    func testMapsSafeSearchLevels() throws {
        func value(_ engine: SerpApiImageSearchProvider.Engine, _ level: SafeSearch, _ name: String) throws -> String? {
            try provider(engine, safeSearch: level, StubHTTPClient([]))
                .makeRequest(query: "cats", page: 0, offset: 0, remaining: 10).queryValue(name)
        }
        XCTAssertEqual(try value(.googleImages, .off, "safe"), "off")
        XCTAssertEqual(try value(.googleImages, .moderate, "safe"), "active")
        XCTAssertEqual(try value(.googleImages, .strict, "safe"), "active")
        XCTAssertEqual(try value(.bingImages, .off, "safeSearch"), "off")
        XCTAssertEqual(try value(.bingImages, .moderate, "safeSearch"), "moderate")
        XCTAssertEqual(try value(.bingImages, .strict, "safeSearch"), "strict")
    }

    func testSafeSearchDefaultsToOff() {
        XCTAssertEqual(SerpApiImageSearchProvider(apiKey: "KEY", engine: .googleImages).safeSearch, .off)
        XCTAssertEqual(GoogleImageSearchProvider(apiKey: "KEY", searchEngineID: "CX").safeSearch, .off)
    }

    func testGooglePagesWithIjn() async throws {
        let client = StubHTTPClient([
            .init(body: page(1...100) { self.googleItem($0) }),
            .init(body: page(101...200) { self.googleItem($0) }),
        ])

        let results = try await provider(.googleImages, client).search(query: "cats", count: 150)

        XCTAssertEqual(results.count, 150)
        XCTAssertEqual(client.requests.map { $0.queryValue("ijn") }, ["0", "1"])
    }

    func testGoogleCanReturnAThousandResults() async throws {
        let pages = (0..<10).map { index in
            StubHTTPClient.Response(body: page((index * 100 + 1)...(index * 100 + 100)) { self.googleItem($0) })
        }
        let client = StubHTTPClient(pages)

        let results = try await provider(.googleImages, client).search(query: "cats", count: 1000)

        XCTAssertEqual(results.count, 1000)
        XCTAssertEqual(client.requests.count, 10)
    }

    func testBingPagesByOffset() async throws {
        let client = StubHTTPClient([
            .init(body: page(1...35) { self.bingItem($0) }),
            .init(body: page(36...60) { self.bingItem($0) }),
        ])

        let results = try await provider(.bingImages, client).search(query: "dogs", count: 50)

        XCTAssertEqual(results.count, 50)
        XCTAssertEqual(client.requests.map { $0.queryValue("first") }, ["1", "36"])
        XCTAssertEqual(client.requests.map { $0.queryValue("count") }, ["50", "15"])
    }

    func testStopsWhenAPageAddsNothingNew() async throws {
        let client = StubHTTPClient([
            .init(body: page(1...4) { self.googleItem($0) }),
            .init(body: page(1...4) { self.googleItem($0) }),
            .init(body: page(5...8) { self.googleItem($0) }),
        ])

        let results = try await provider(.googleImages, client).search(query: "rare thing", count: 20)

        XCTAssertEqual(results.count, 4)
        XCTAssertEqual(client.requests.count, 2)
    }

    func testCapsRequestsPerSearch() async throws {
        let pages = (0..<(SerpApiImageSearchProvider.maxRequests + 5)).map { index in
            StubHTTPClient.Response(body: page((index * 2 + 1)...(index * 2 + 2)) { self.bingItem($0) })
        }
        let client = StubHTTPClient(pages)

        let results = try await provider(.bingImages, client).search(query: "dogs", count: 100)

        XCTAssertEqual(client.requests.count, SerpApiImageSearchProvider.maxRequests)
        XCTAssertEqual(results.count, SerpApiImageSearchProvider.maxRequests * 2)
    }

    func testNoResultsIsAnEmptyListNotAnError() async throws {
        let body = "{\"search_metadata\": {\"status\": \"Success\"}, \"error\": \"Google hasn't returned any results for this query.\"}"
        let client = StubHTTPClient([.init(body: body)])

        let results = try await provider(.googleImages, client).search(query: "zxqv", count: 10)
        XCTAssertTrue(results.isEmpty)
    }

    func testDropsInsecureAndDuplicateImages() async throws {
        let body = "{\"images_results\": [\(googleItem(1)), \(googleItem(2, scheme: "http")), \(googleItem(1)), {\"title\": \"No image\"}]}"
        let client = StubHTTPClient([.init(body: body), .init(body: "{}")])

        let results = try await provider(.googleImages, client).search(query: "cats", count: 3)
        XCTAssertEqual(results.map(\.title), ["Cat 1"])
    }

    func testToleratesOddlyTypedFields() async throws {
        let body = """
        {"images_results": [{"title": 7, "original": "https://img.example.com/1.jpg", "original_width": "wide", "link": null}]}
        """
        let client = StubHTTPClient([.init(body: body)])

        let results = try await provider(.googleImages, client).search(query: "cats", count: 1)
        XCTAssertEqual(results, [ImageResult(title: "", imageURL: URL(string: "https://img.example.com/1.jpg")!)])
    }

    func testValidatesInputBeforeNetworking() async {
        let client = StubHTTPClient([])
        await XCTAssertThrowsAsync(try await provider(.googleImages, client).search(query: "   ", count: 5), .emptyQuery)
        await XCTAssertThrowsAsync(
            try await provider(.bingImages, key: "", client).search(query: "cats", count: 5),
            .missingCredentials(provider: "SerpApi")
        )
        XCTAssertTrue(client.requests.isEmpty)
    }

    func testSurfacesSerpApiErrorMessage() async {
        let client = StubHTTPClient([.init(statusCode: 401, body: "{\"error\": \"Invalid API key. Your API key should be here: https://serpapi.com/manage-api-key\"}")])
        await XCTAssertThrowsAsync(
            try await provider(.googleImages, client).search(query: "cats", count: 5),
            .httpStatus(401, message: "Invalid API key. Your API key should be here: https://serpapi.com/manage-api-key")
        )
    }

    func testHTTPErrorWithoutABody() async {
        let client = StubHTTPClient([.init(statusCode: 500, body: "<html>oops</html>")])
        await XCTAssertThrowsAsync(try await provider(.bingImages, client).search(query: "cats", count: 5), .httpStatus(500))
    }

    func testProviderFactory() {
        let credentials = SearchCredentials(serpApiKey: "s", googleAPIKey: "g", googleSearchEngineID: "cx")

        let google = SearchProviderKind.google.makeProvider(credentials: credentials) as? SerpApiImageSearchProvider
        XCTAssertEqual(google?.engine, .googleImages)
        XCTAssertEqual(google?.apiKey, "s")
        XCTAssertEqual(google?.safeSearch, .off)

        let bing = SearchProviderKind.bing.makeProvider(credentials: credentials, safeSearch: .strict) as? SerpApiImageSearchProvider
        XCTAssertEqual(bing?.engine, .bingImages)
        XCTAssertEqual(bing?.safeSearch, .strict)

        let legacy = SearchProviderKind.googleCustomSearch.makeProvider(credentials: credentials) as? GoogleImageSearchProvider
        XCTAssertEqual(legacy?.apiKey, "g")
        XCTAssertEqual(legacy?.searchEngineID, "cx")

        XCTAssertTrue(SearchProviderKind.google.usesSerpApi)
        XCTAssertFalse(SearchProviderKind.googleCustomSearch.usesSerpApi)
    }
}
