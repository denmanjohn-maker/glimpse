import SwiftUI
import GlimpseCore

/// The search box: a text field with a chevron on the right that lists past
/// searches. Shows an Incognito badge, and no history, while Incognito is on.
struct SearchField: View {
    @Bindable var model: AppModel
    var isFocused: FocusState<Bool>.Binding
    @State private var confirmingClear = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: model.isIncognito ? "eye.slash" : "magnifyingglass")
                .foregroundStyle(model.isIncognito ? AnyShapeStyle(Color.purple) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)

            TextField("Search for images", text: $model.query)
                .textFieldStyle(.plain)
                .focused(isFocused)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                #endif
                .onSubmit { model.search() }

            if !model.query.isEmpty {
                Button {
                    model.query = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Clear Search Text")
            }

            if model.isIncognito {
                Text("Incognito")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.purple)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.purple.opacity(0.15)))
                    .fixedSize()
            }

            historyMenu
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7).fill(.quaternary))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .strokeBorder(model.isIncognito ? Color.purple.opacity(0.6) : .clear)
        )
        .frame(minWidth: 220, idealWidth: 380, maxWidth: 460)
        .confirmationDialog("Clear Search History?", isPresented: $confirmingClear) {
            ClearHistoryButtons(model: model)
        } message: {
            Text("Pinned searches are kept unless you clear everything.")
        }
    }

    private var historyMenu: some View {
        Menu {
            HistoryMenuContent(model: model) { confirmingClear = true }
        } label: {
            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Search History")
        .accessibilityLabel("Search History")
    }
}

/// The history list and its actions, shared by the search field's chevron and
/// the History menu in the menu bar.
struct HistoryMenuContent: View {
    @Bindable var model: AppModel
    /// Asks for confirmation before clearing.
    let onClear: () -> Void

    var body: some View {
        let history = model.history
        if model.isIncognito {
            Text("History is hidden and not recorded in Incognito")
        } else if history.isEmpty {
            Text("No recent searches")
        } else {
            if !history.pinned.isEmpty {
                Section("Pinned") {
                    ForEach(history.pinned) { entry in entryButton(entry) }
                }
            }
            if !history.recent.isEmpty {
                Section("Recent") {
                    ForEach(history.recent) { entry in entryButton(entry) }
                }
            }

            Divider()

            Menu("Pin or Unpin") {
                ForEach(history.pinned + history.recent) { entry in
                    Toggle(entry.query, isOn: Binding(
                        get: { entry.isPinned },
                        set: { _ in model.togglePin(entry) }
                    ))
                }
            }
            Menu("Remove") {
                ForEach(history.pinned + history.recent) { entry in
                    Button(entry.query) { model.removeFromHistory(entry) }
                }
            }
            Button("Clear History…", role: .destructive, action: onClear)
        }

        Divider()
        Toggle(isOn: $model.isIncognito) {
            Label("Incognito", systemImage: "eye.slash")
        }
    }

    private func entryButton(_ entry: SearchHistoryEntry) -> some View {
        Button {
            model.runHistoryEntry(entry)
        } label: {
            Label(
                "\(entry.query)  ·  \(entry.provider.displayName)",
                systemImage: entry.isPinned ? "pin.fill" : "clock"
            )
        }
    }
}

/// The choices of the "Clear Search History?" confirmation.
struct ClearHistoryButtons: View {
    let model: AppModel

    var body: some View {
        Button("Clear Recent Searches", role: .destructive) {
            model.clearHistory(keepPinned: true)
        }
        if !model.history.pinned.isEmpty {
            Button("Clear All, Including Pinned", role: .destructive) {
                model.clearHistory(keepPinned: false)
            }
        }
        Button("Cancel", role: .cancel) {}
    }
}
