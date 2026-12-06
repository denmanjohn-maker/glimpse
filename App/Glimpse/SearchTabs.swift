import SwiftUI
import Observation

/// The tabs of one window, each with its own `SearchSession`. Kept in memory
/// only, so nothing about them (Incognito searches included) reaches the disk.
@MainActor
@Observable
final class SearchTabs {
    private(set) var tabs: [SearchSession]
    var selectedID: SearchSession.ID

    @ObservationIgnored let app: AppModel

    init(app: AppModel) {
        self.app = app
        let first = SearchSession(app: app)
        tabs = [first]
        selectedID = first.id
    }

    /// The tab on screen. There is always at least one.
    var selected: SearchSession {
        tabs.first { $0.id == selectedID } ?? tabs[0]
    }

    /// Opens an empty tab after the current one and shows it.
    func newTab() {
        let tab = SearchSession(app: app)
        let index = tabs.firstIndex { $0.id == selectedID }.map { $0 + 1 } ?? tabs.endIndex
        tabs.insert(tab, at: index)
        selectedID = tab.id
    }

    /// Closes a tab and shows its right-hand neighbour (or the left one when
    /// it was last). Closing the only tab leaves a fresh, empty one.
    func close(_ id: SearchSession.ID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[index].cancel()
        tabs.remove(at: index)
        if tabs.isEmpty {
            let tab = SearchSession(app: app)
            tabs = [tab]
            selectedID = tab.id
        } else if selectedID == id {
            selectedID = tabs[min(index, tabs.count - 1)].id
        }
    }

    func closeOthers(than id: SearchSession.ID) {
        for tab in tabs where tab.id != id { tab.cancel() }
        tabs.removeAll { $0.id != id }
        selectedID = id
    }

    func selectNext() { step(by: 1) }
    func selectPrevious() { step(by: -1) }

    private func step(by offset: Int) {
        guard let index = tabs.firstIndex(where: { $0.id == selectedID }) else { return }
        let count = tabs.count
        selectedID = tabs[((index + offset) % count + count) % count].id
    }
}

/// The focused window's tabs, for the menu bar commands.
struct SearchTabsKey: FocusedValueKey {
    typealias Value = SearchTabs
}

extension FocusedValues {
    var searchTabs: SearchTabs? {
        get { self[SearchTabsKey.self] }
        set { self[SearchTabsKey.self] = newValue }
    }
}
