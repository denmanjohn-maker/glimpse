import Foundation

/// One remembered search: what was typed and which engine ran it.
public struct SearchHistoryEntry: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var query: String
    /// The engine the search last ran on, restored when the entry is picked.
    public var provider: SearchProviderKind
    public var lastSearched: Date
    /// Pinned entries are listed first and are never pruned by the limit.
    public var isPinned: Bool

    public init(
        id: UUID = UUID(),
        query: String,
        provider: SearchProviderKind,
        lastSearched: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.query = query
        self.provider = provider
        self.lastSearched = lastSearched
        self.isPinned = isPinned
    }
}

/// Recent and pinned searches, newest first. A value type with no UI or
/// storage of its own; the app persists it as JSON.
public struct SearchHistory: Codable, Equatable, Sendable {
    /// Default number of unpinned searches kept.
    public static let defaultLimit = 50
    public static let limitRange = 10...200

    public private(set) var entries: [SearchHistoryEntry]
    /// Maximum number of unpinned entries. Lowering it prunes right away.
    public var limit: Int {
        didSet {
            limit = min(max(limit, Self.limitRange.lowerBound), Self.limitRange.upperBound)
            prune()
        }
    }

    public init(entries: [SearchHistoryEntry] = [], limit: Int = SearchHistory.defaultLimit) {
        self.entries = entries
        self.limit = min(max(limit, Self.limitRange.lowerBound), Self.limitRange.upperBound)
        sort()
        prune()
    }

    public var isEmpty: Bool { entries.isEmpty }

    /// Pinned entries, most recently searched first.
    public var pinned: [SearchHistoryEntry] { entries.filter(\.isPinned) }
    /// Unpinned entries, most recently searched first.
    public var recent: [SearchHistoryEntry] { entries.filter { !$0.isPinned } }

    /// Remembers a search. Blank queries are ignored. A query already in the
    /// history (ignoring case and surrounding spaces) moves to the top, takes
    /// the new spelling and engine, and keeps its pin.
    public mutating func record(query: String, provider: SearchProviderKind, at date: Date = Date()) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let index = entries.firstIndex(where: { Self.normalized($0.query) == Self.normalized(trimmed) }) {
            entries[index].query = trimmed
            entries[index].provider = provider
            entries[index].lastSearched = date
        } else {
            entries.append(SearchHistoryEntry(query: trimmed, provider: provider, lastSearched: date))
        }
        sort()
        prune()
    }

    public mutating func togglePin(_ id: SearchHistoryEntry.ID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].isPinned.toggle()
        prune()
    }

    public mutating func remove(_ id: SearchHistoryEntry.ID) {
        entries.removeAll { $0.id == id }
    }

    /// Forgets the recent searches, and the pinned ones too unless `keepPinned`.
    public mutating func clear(keepPinned: Bool = true) {
        entries.removeAll { !keepPinned || !$0.isPinned }
    }

    /// Entries whose query starts with, or contains a word starting with,
    /// `prefix` (ignoring case). Pinned first, then newest first.
    public func matches(prefix: String) -> [SearchHistoryEntry] {
        let needle = Self.normalized(prefix)
        guard !needle.isEmpty else { return pinned + recent }
        let found = entries.filter { entry in
            let query = Self.normalized(entry.query)
            return query.hasPrefix(needle)
                || query.split(separator: " ").contains { $0.hasPrefix(needle) }
        }
        return found.filter(\.isPinned) + found.filter { !$0.isPinned }
    }

    private mutating func sort() {
        entries.sort { $0.lastSearched > $1.lastSearched }
    }

    /// Drops the oldest unpinned entries beyond `limit`. Entries are sorted
    /// newest first, so the first `limit` unpinned ones are kept.
    private mutating func prune() {
        var kept = 0
        entries.removeAll { entry in
            guard !entry.isPinned else { return false }
            kept += 1
            return kept > limit
        }
    }

    private static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
