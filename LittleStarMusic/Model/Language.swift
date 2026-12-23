import Foundation

@MainActor
enum Language: String, CaseIterable, Identifiable {
    case chinese = "zh-Hant"
    case english = "en"

    static var current = Bundle.main.preferredLocalizations.first.flatMap(Language.init) ?? .chinese

    nonisolated var id: String { rawValue }

    var bundle: Bundle {
        Bundle.main.path(forResource: rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    func choose() {
        Self.current = self
        UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
    }
}

@MainActor
func tr(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: Language.current.bundle)
}
