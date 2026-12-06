import SwiftUI
import GlimpseCore

/// The tab commands and the "History" and "Slideshow" menus in the menu bar.
/// Tab and History items act on the focused window's current tab; History
/// also toggles Incognito. Slideshow has transition, timing and second
/// display, usable before and during a slideshow, and edits the shared
/// `AppModel`, so a running slideshow follows along.
struct SlideshowCommands: Commands {
    @Bindable var model: AppModel
    /// The tabs of the focused window, if any.
    @FocusedValue(\.searchTabs) private var tabs

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") { tabs?.newTab() }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(tabs == nil)
            // Takes ⌘W from Close (window) only while there is a tab to
            // close, so the last tab's ⌘W still closes the window.
            Button("Close Tab") {
                if let tabs { tabs.close(tabs.selectedID) }
            }
            .keyboardShortcut(hasSeveralTabs ? KeyboardShortcut("w", modifiers: .command) : nil)
            .disabled(!hasSeveralTabs)
        }

        CommandGroup(before: .windowArrangement) {
            Button("Show Next Tab") { tabs?.selectNext() }
                .keyboardShortcut(.tab, modifiers: .control)
                .disabled(!hasSeveralTabs)
            Button("Show Previous Tab") { tabs?.selectPrevious() }
                .keyboardShortcut(.tab, modifiers: [.control, .shift])
                .disabled(!hasSeveralTabs)
            Divider()
        }

        CommandMenu("History") {
            Button("Find Images") { tabs?.selected.focusSearchRequests += 1 }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(tabs == nil)
            Toggle("Incognito", isOn: $model.isIncognito)
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            if model.isIncognito {
                Text("History is hidden in Incognito")
            } else if model.history.isEmpty {
                Text("No recent searches")
            } else {
                ForEach((model.history.pinned + model.history.recent).prefix(15)) { entry in
                    Button {
                        tabs?.selected.runHistoryEntry(entry)
                    } label: {
                        Label(entry.query, systemImage: entry.isPinned ? "pin.fill" : "clock")
                    }
                    .disabled(tabs == nil)
                }
                Divider()
                Button("Clear Recent Searches") { model.clearHistory(keepPinned: true) }
            }
        }

        CommandMenu("Slideshow") {
            Picker("Transition", selection: $model.transition) {
                ForEach(SlideTransition.allCases) { transition in
                    Text(transition.displayName).tag(transition)
                }
            }

            Picker("Seconds per Image", selection: $model.slideInterval) {
                ForEach(model.intervalChoices, id: \.self) { seconds in
                    Text("\(Int(seconds)) seconds").tag(seconds)
                }
            }

            Button("Longer per Image") {
                model.slideInterval = min(model.slideInterval + 1, AppModel.intervalRange.upperBound)
            }
            .keyboardShortcut("]", modifiers: .command)

            Button("Shorter per Image") {
                model.slideInterval = max(model.slideInterval - 1, AppModel.intervalRange.lowerBound)
            }
            .keyboardShortcut("[", modifiers: .command)

            Divider()

            Toggle("Shuffle", isOn: $model.shuffleSlides)
            Toggle("Loop", isOn: $model.loopSlides)

            #if os(macOS)
            Divider()
            secondDisplayMenu
            #endif
        }
    }

    private var hasSeveralTabs: Bool { (tabs?.tabs.count ?? 0) > 1 }

    #if os(macOS)
    @ViewBuilder
    private var secondDisplayMenu: some View {
        // Read so the menu is rebuilt when displays come and go.
        let _ = model.displayChanges
        let output = ExternalDisplayWindow.shared
        let screens = output.otherScreens()
        Menu("Show on Second Display") {
            if screens.isEmpty {
                Text("No other display connected")
                Text("For AirPlay: Control Center → Screen Mirroring,")
                Text("choose the display, then pick it here.")
            } else {
                ForEach(screens, id: \.self) { screen in
                    Toggle(screen.localizedName, isOn: Binding(
                        get: { output.isPreferred(screen, model: model) },
                        set: { isOn in
                            if isOn {
                                output.remember(screen, model: model)
                                // A running slideshow moves there right away;
                                // otherwise the next one starts there.
                                if model.externalOwner != nil {
                                    output.show(on: screen, model: model)
                                }
                            } else {
                                output.remember(nil, model: model)
                                output.close(model: model)
                            }
                        }
                    ))
                }
            }
            if model.preferredExternalDisplay != nil {
                Divider()
                Button("Off") {
                    output.remember(nil, model: model)
                    output.close(model: model)
                }
            }
        }
    }
    #endif
}
