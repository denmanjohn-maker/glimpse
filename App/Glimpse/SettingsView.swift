import SwiftUI
import GlimpseCore

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var confirmingClear = false
    @State private var confirmingSafeSearchOff = false

    var body: some View {
        Form {
            Section {
                Picker("Default Engine", selection: $model.lastProviderKind) {
                    ForEach(AppModel.availableProviders) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                Stepper("Results: \(model.resultCount)", value: $model.resultCount, in: 50...1000, step: 50)
                Picker("SafeSearch", selection: safeSearchSelection) {
                    ForEach(SafeSearch.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .alert("Turn Off SafeSearch?", isPresented: $confirmingSafeSearchOff) {
                    Button("I’m 18 or Older", role: .destructive) { model.safeSearch = .off }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("With SafeSearch off, the search engine filters nothing, and results can include explicit adult images. Only turn it off if you are 18 or older.")
                }
            } header: {
                Text("Search")
            } footer: {
                Text("Each tab keeps its own engine, picked in the toolbar; new tabs start on the default. SafeSearch Off asks the search engine not to filter anything, so results can include explicit adult images, and is only for people 18 or older. Google only offers Off and Strict; Moderate uses Strict there.")
            }

            Section {
                Toggle("Incognito", isOn: $model.isIncognito)
                Stepper(
                    "Remember up to \(model.historyLimit) searches",
                    value: $model.historyLimit,
                    in: SearchHistory.limitRange,
                    step: 10
                )
                LabeledContent("Saved", value: "\(model.history.pinned.count) pinned, \(model.history.recent.count) recent")
                Button("Clear History…", role: .destructive) { confirmingClear = true }
                    .disabled(model.history.isEmpty)
                    .confirmationDialog("Clear Search History?", isPresented: $confirmingClear) {
                        ClearHistoryButtons(model: model)
                    } message: {
                        Text("Pinned searches are kept unless you clear everything.")
                    }
            } header: {
                Text("History")
            } footer: {
                Text("Past searches are listed under the chevron in the search box, with the engine each one used. Pinned searches stay at the top and are never dropped. In Incognito, searches are not recorded and the history is hidden. Images and search responses are only cached in memory, never on disk. The search engine and SerpApi still receive the search.")
            }

            Section {
                LabeledContent("Seconds per Image", value: "\(Int(model.slideInterval))")
                Slider(
                    value: $model.slideInterval,
                    in: Slideshow.minimumInterval...Slideshow.maximumInterval,
                    step: 1
                )
                Picker("Transition", selection: $model.transition) {
                    ForEach(SlideTransition.allCases) { transition in
                        Text(transition.displayName).tag(transition)
                    }
                }
                Toggle("Shuffle", isOn: $model.shuffleSlides)
                Toggle("Loop", isOn: $model.loopSlides)
            } header: {
                Text("Slideshow")
            } footer: {
                Text("Timing and transition can also be changed while a slideshow is playing. To show it on an Apple TV or other AirPlay display, turn on Screen Mirroring to it in Control Center, then use the AirPlay button in the slideshow.")
            }

            Section {
                SecureField("API Key", text: $model.credentials.serpApiKey)
                Link("Get a key at serpapi.com", destination: AppLinks.serpApiKey)
            } header: {
                Text("SerpApi (Google and Bing)")
            } footer: {
                Text("One SerpApi key searches both Google Images and Bing Images. Each search uses about one credit per 100 Google results or per 150 Bing results, so large result counts use several credits. Google CSE (legacy) returns at most 100.")
            }

            #if os(macOS)
            Section {
                SecureField("API Key", text: $model.credentials.googleAPIKey)
                TextField("Search Engine ID (cx)", text: $model.credentials.googleSearchEngineID)
                    .autocorrectionDisabled()
            } header: {
                Text("Google Custom Search (legacy)")
            } footer: {
                Text("Only for existing Custom Search JSON API keys. Google closed this API to new customers and switches it off on January 1, 2027.")
            }
            #endif

            Section {
                Link("Privacy Policy", destination: AppLinks.privacyPolicy)
                Link("Support", destination: AppLinks.support)
                Link("Website", destination: AppLinks.website)
                LabeledContent("Version", value: AppLinks.versionString)
            } header: {
                Text("About")
            } footer: {
                Text("Glimpse collects no data and has no analytics or ads. Your searches go to SerpApi and the search engine; images load straight from the sites that host them.")
            }
        }
        .formStyle(.grouped)
    }

    /// Choosing Off asks for an 18+ confirmation first, every time.
    private var safeSearchSelection: Binding<SafeSearch> {
        Binding(
            get: { model.safeSearch },
            set: { level in
                if level == .off, model.safeSearch != .off {
                    confirmingSafeSearchOff = true
                } else {
                    model.safeSearch = level
                }
            }
        )
    }
}
