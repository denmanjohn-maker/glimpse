import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import GlimpseCore

/// Returns canned responses in order and records the requests it receives.
final class StubHTTPClient: HTTPClient, @unchecked Sendable {
    struct Response {
        var statusCode: Int = 200
        var body: String
    }

    private let lock = NSLock()
    private var responses: [Response]
    private var _requests: [URLRequest] = []

    init(_ responses: [Response]) {
        self.responses = responses
    }

    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return _requests
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.lock(); defer { lock.unlock() }
        _requests.append(request)
        guard !responses.isEmpty else { throw URLError(.badServerResponse) }
        let next = responses.removeFirst()
        let response = HTTPURLResponse(url: request.url!, statusCode: next.statusCode, httpVersion: nil, headerFields: nil)!
        return (Data(next.body.utf8), response)
    }
}

extension URLRequest {
    func queryValue(_ name: String) -> String? {
        guard let url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        return components.queryItems?.first(where: { $0.name == name })?.value
    }
}
