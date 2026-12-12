import SwiftUI

enum InterfaceLanguage: String, CaseIterable {
    case system
    case english = "en"
    case german = "de"
    case brazilianPortuguese = "pt-BR"

    func menuTitle(in localization: InterfaceLocalization) -> String {
        switch self {
        case .system: return localization.string("System Default")
        case .english: return "English"
        case .german: return "Deutsch"
        case .brazilianPortuguese: return "Português (Brasil)"
        }
    }

    func localeIdentifier(preferredLanguages: [String]) -> String {
        guard self == .system else { return rawValue }

        let supported = Self.allCases.filter { $0 != .system }.map(\.rawValue)
        return Bundle.preferredLocalizations(from: supported, forPreferences: preferredLanguages)
            .first ?? Self.english.rawValue
    }
}

struct InterfaceLocalization {
    let locale: Locale
    private let bundle: Bundle
    private let englishBundle: Bundle

    init(language: InterfaceLanguage, bundle: Bundle = .main,
         preferredLanguages: [String] = Locale.preferredLanguages) {
        let identifier = language.localeIdentifier(preferredLanguages: preferredLanguages)
        englishBundle = Self.localizedBundle(for: InterfaceLanguage.english.rawValue, in: bundle) ?? bundle

        if let localizedBundle = Self.localizedBundle(for: identifier, in: bundle) {
            self.bundle = localizedBundle
            locale = Locale(identifier: identifier)
        } else {
            self.bundle = englishBundle
            locale = Locale(identifier: InterfaceLanguage.english.rawValue)
        }
    }

    func string(_ key: String) -> String {
        let fallback = englishBundle.localizedString(forKey: key, value: nil, table: nil)
        return bundle.localizedString(forKey: key, value: fallback, table: nil)
    }

    private static func localizedBundle(for identifier: String, in bundle: Bundle) -> Bundle? {
        bundle.url(forResource: identifier, withExtension: "lproj").flatMap(Bundle.init(url:))
    }
}

private struct InterfaceLocalizationKey: EnvironmentKey {
    static let defaultValue = InterfaceLocalization(language: .system)
}

extension EnvironmentValues {
    var interfaceLocalization: InterfaceLocalization {
        get { self[InterfaceLocalizationKey.self] }
        set { self[InterfaceLocalizationKey.self] = newValue }
    }
}
