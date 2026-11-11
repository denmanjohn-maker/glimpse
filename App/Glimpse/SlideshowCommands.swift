import SwiftUI

/// The "Slideshow" menu in the menu bar: transition, timing and second
/// display, usable before and during a slideshow. Every item edits the shared
/// `AppModel`, so a running slideshow follows along.
struct SlideshowCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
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

    #if os(macOS)
    @ViewBuilder
    private var secondDisplayMenu: some View {
        // Read so the menu is rebuilt when displays come and go.
        let _ = model.displayChanges
        let screens = ExternalDisplayWindow.otherScreens(than: nil)
        Menu("Show on Second Display") {
            if screens.isEmpty {
                Text("No other display connected")
                Text("For AirPlay: Control Center → Screen Mirroring,")
                Text("choose the display, then pick it here.")
            } else {
                ForEach(screens, id: \.self) { screen in
                    Toggle(screen.localizedName, isOn: Binding(
                        get: { model.preferredExternalDisplay == screen.localizedName },
                        set: { isOn in
                            if isOn {
                                model.preferredExternalDisplay = screen.localizedName
                                // A running slideshow moves there right away;
                                // otherwise the next one starts there.
                                if model.externalSlide != nil {
                                    ExternalDisplayWindow.shared.show(on: screen, model: model)
                                }
                            } else {
                                model.preferredExternalDisplay = nil
                                ExternalDisplayWindow.shared.close(model: model)
                            }
                        }
                    ))
                }
            }
            if model.preferredExternalDisplay != nil {
                Divider()
                Button("Off") {
                    model.preferredExternalDisplay = nil
                    ExternalDisplayWindow.shared.close(model: model)
                }
            }
        }
    }
    #endif
}
