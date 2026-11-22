import XCTest
@testable import GlimpseCore

final class SearchHistoryTests: XCTestCase {
    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    func testRecordsNewestFirstAndIgnoresBlankQueries() {
        var history = SearchHistory()
        history.record(query: "cats", provider: .google, at: date(1))
        history.record(query: "   ", provider: .google, at: date(2))
        history.record(query: " dogs ", provider: .bing, at: date(3))

        XCTAssertEqual(history.entries.map(\.query), ["dogs", "cats"])
        XCTAssertEqual(history.entries.first?.provider, .bing)
    }

    func testRepeatedQueryMovesToTopWithoutDuplicating() {
        var history = SearchHistory()
        history.record(query: "Cats", provider: .google, at: date(1))
        history.record(query: "dogs", provider: .google, at: date(2))
        let id = history.entries.last!.id
        history.record(query: "  cats", provider: .bing, at: date(3))

        XCTAssertEqual(history.entries.count, 2)
        XCTAssertEqual(history.entries.first?.id, id)
        XCTAssertEqual(history.entries.first?.query, "cats")
        XCTAssertEqual(history.entries.first?.provider, .bing)
    }

    func testLimitPrunesOldestUnpinnedButKeepsPinned() {
        var history = SearchHistory(limit: 10)
        history.record(query: "pinned", provider: .google, at: date(0))
        history.togglePin(history.entries[0].id)
        for i in 1...12 {
            history.record(query: "q\(i)", provider: .google, at: date(TimeInterval(i)))
        }

        XCTAssertEqual(history.recent.count, 10)
        XCTAssertEqual(history.recent.first?.query, "q12")
        XCTAssertEqual(history.recent.last?.query, "q3")
        XCTAssertEqual(history.pinned.map(\.query), ["pinned"])

        history.limit = 1 // clamped to the minimum
        XCTAssertEqual(history.limit, SearchHistory.limitRange.lowerBound)
    }

    func testRepeatingPinnedQueryKeepsPin() {
        var history = SearchHistory()
        history.record(query: "cats", provider: .google, at: date(1))
        history.togglePin(history.entries[0].id)
        history.record(query: "CATS", provider: .bing, at: date(2))

        XCTAssertEqual(history.pinned.count, 1)
        XCTAssertTrue(history.recent.isEmpty)
    }

    func testRemoveAndClear() {
        var history = SearchHistory()
        history.record(query: "a", provider: .google, at: date(1))
        history.record(query: "b", provider: .google, at: date(2))
        history.record(query: "c", provider: .google, at: date(3))
        history.togglePin(history.entries.first { $0.query == "a" }!.id)
        history.remove(history.entries.first { $0.query == "b" }!.id)
        XCTAssertEqual(history.entries.map(\.query), ["c", "a"])

        history.clear(keepPinned: true)
        XCTAssertEqual(history.entries.map(\.query), ["a"])
        history.clear(keepPinned: false)
        XCTAssertTrue(history.isEmpty)
    }

    func testMatchesPrefixOfQueryOrWord() {
        var history = SearchHistory()
        history.record(query: "red pandas", provider: .google, at: date(1))
        history.record(query: "pancakes", provider: .google, at: date(2))
        history.record(query: "dogs", provider: .google, at: date(3))
        history.togglePin(history.entries.first { $0.query == "red pandas" }!.id)

        XCTAssertEqual(history.matches(prefix: "PAN").map(\.query), ["red pandas", "pancakes"])
        XCTAssertEqual(history.matches(prefix: "").count, 3)
        XCTAssertTrue(history.matches(prefix: "zebra").isEmpty)
    }

    func testCodableRoundTrip() throws {
        var history = SearchHistory(limit: 20)
        history.record(query: "cats", provider: .bing, at: date(1))
        history.togglePin(history.entries[0].id)

        let data = try JSONEncoder().encode(history)
        let decoded = try JSONDecoder().decode(SearchHistory.self, from: data)
        XCTAssertEqual(decoded, history)
        XCTAssertEqual(decoded.limit, 20)
    }
}
