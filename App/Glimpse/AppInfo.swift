import Foundation

/// Web pages the app links to. The privacy policy and support pages are the
/// same URLs given to App Store Connect; they are served by GitHub Pages from
/// the repository's `docs/` folder.
enum AppLinks {
    static let website = URL(string: "https://denmanjohn-maker.github.io/glimpse/")!
    static let privacyPolicy = URL(string: "https://denmanjohn-maker.github.io/glimpse/privacy.html")!
    static let support = URL(string: "https://denmanjohn-maker.github.io/glimpse/support.html")!
    static let serpApiKey = URL(string: "https://serpapi.com/manage-api-key")!

    /// "0.5.0 (5)", from the bundle's Info.plist.
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
