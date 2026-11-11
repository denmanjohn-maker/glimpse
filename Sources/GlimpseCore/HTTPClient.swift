import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Minimal HTTP abstraction so providers can be unit tested without the network.
public protocol HTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ImageSearchError.invalidResponse
        }
        return (data, httpResponse)
    }
}

extension HTTPClient {
    func fetchJSON<T: Decodable>(_ type: T.Type, for request: URLRequest) async throws -> T {
        let (data, response) = try await data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            throw ImageSearchError.httpStatus(response.statusCode, message: ServiceErrorBody.message(in: data))
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ImageSearchError.invalidResponse
        }
    }
}

/// The error explanation search services put in a failed response's body:
/// `{"error": "..."}` (SerpApi) or `{"error": {"message": "..."}}` (Google).
enum ServiceErrorBody {
    private struct Body: Decodable {
        enum Detail: Decodable {
            case text(String)
            case object(message: String?)

            private struct Object: Decodable { let message: String? }

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let text = try? container.decode(String.self) {
                    self = .text(text)
                } else {
                    self = .object(message: try container.decode(Object.self).message)
                }
            }
        }

        let error: Detail?
    }

    static func message(in data: Data) -> String? {
        guard let detail = (try? JSONDecoder().decode(Body.self, from: data))?.error else { return nil }
        let text: String?
        switch detail {
        case .text(let value): text = value
        case .object(let message): text = message
        }
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
