import SwiftUI

/// The content of one window: its own tabs, showing the selected one.
struct WindowRoot: View {
    let model: AppModel
    @State private var tabs: SearchTabs

    init(model: AppModel) {
        self.model = model
        _tabs = State(initialValue: SearchTabs(app: model))
    }

    var body: some View {
        let session = tabs.selected
        // A fresh view per tab, so each keeps its own slideshow and focus.
        SearchView(model: model, tabs: tabs, session: session)
            .id(session.id)
            .focusedSceneValue(\.searchTabs, tabs)
    }
}

/// A row of tabs above the results. Shown only while a window has two or
/// more tabs, so a single-tab window looks as it always has.
struct TabStrip: View {
    let tabs: SearchTabs

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tabs.tabs) { tab in
                            TabItem(tabs: tabs, session: tab)
                                .id(tab.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .onAppear { proxy.scrollTo(tabs.selectedID) }
                .onChange(of: tabs.selectedID) { _, id in
                    withAnimation { proxy.scrollTo(id) }
                }
            }

            Button {
                tabs.newTab()
            } label: {
                Image(systemName: "plus")
                    .frame(width: 28, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.trailing, 6)
            .help("New Tab")
            .accessibilityLabel("New Tab")
        }
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct TabItem: View {
    let tabs: SearchTabs
    let session: SearchSession
    @State private var isHovering = false

    private var isSelected: Bool { tabs.selectedID == session.id }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                tabs.close(session.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .opacity(isSelected || isHovering ? 1 : 0)
            .help("Close Tab")
            .accessibilityLabel("Close \(session.title)")

            if session.phase == .searching {
                ProgressView()
                    .controlSize(.mini)
            }

            Text(session.title)
                .font(.callout)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .frame(maxWidth: .infinity)

            // Balances the close button so the title stays centred.
            Color.clear.frame(width: 16, height: 16)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(minWidth: 110, idealWidth: 170, maxWidth: 220)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .onTapGesture { tabs.selectedID = session.id }
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("Close Tab") { tabs.close(session.id) }
            Button("Close Other Tabs") { tabs.closeOthers(than: session.id) }
                .disabled(tabs.tabs.count < 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? AccessibilityTraits([.isButton, .isSelected]) : .isButton)
        .accessibilityAction { tabs.selectedID = session.id }
    }
}
