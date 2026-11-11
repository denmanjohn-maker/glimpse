import SwiftUI
import GlimpseCore

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section("Search") {
                Picker("Provider", selection: $model.providerKind) {
                    ForEach(SearchProviderKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                Stepper("Results: \(model.resultCount)", value: $model.resultCount, in: 10...100, step: 10)
                Toggle("Safe Search", isOn: $model.safeSearch)
            }

            Section("Slideshow") {
                LabeledContent("Seconds per Image", value: "\(Int(model.slideInterval))")
                Slider(
                    value: $model.slideInterval,
                    in: Slideshow.minimumInterval...Slideshow.maximumInterval,
                    step: 1
                )
            }

            Section {
                SecureField("API Key", text: $model.credentials.googleAPIKey)
                TextField("Search Engine ID (cx)", text: $model.credentials.googleSearchEngineID)
                    .autocorrectionDisabled()
            } header: {
                Text("Google Custom Search")
            } footer: {
                Text("Create a Programmable Search Engine with Image Search enabled and an API key for the Custom Search JSON API.")
            }

            Section {
                SecureField("Subscription Key", text: $model.credentials.bingSubscriptionKey)
            } header: {
                Text("Bing Image Search")
            } footer: {
                Text("Uses the Bing Image Search v7 API (Ocp-Apim-Subscription-Key).")
            }
        }
        .formStyle(.grouped)
    }
}
