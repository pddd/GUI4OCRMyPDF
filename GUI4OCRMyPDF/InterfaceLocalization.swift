import SwiftUI

enum InterfaceLanguage {
    static let system = "system"
    static let english = "en"

    static func translationBundle(in bundle: Bundle) -> Bundle {
        guard let url = bundle.url(forResource: "Translations", withExtension: nil),
              let translations = Bundle(url: url) else { return bundle }
        return translations
    }

    static func available(in bundle: Bundle = .main) -> [String] {
        let translations = translationBundle(in: bundle)
        guard let resources = translations.resourceURL else { return [] }
        return translations.localizations.filter { identifier in
            identifier != "Base" &&
            FileManager.default.fileExists(atPath: resources
                .appendingPathComponent("\(identifier).lproj/Localizable.strings").path)
        }.sorted { menuTitle(for: $0).localizedStandardCompare(menuTitle(for: $1)) == .orderedAscending }
    }

    static func menuTitle(for identifier: String) -> String {
        let locale = Locale(identifier: identifier)
        let name = locale.localizedString(forIdentifier: identifier) ?? identifier
        guard let first = name.first else { return identifier }
        return String(first).uppercased(with: locale) + name.dropFirst()
    }

    static func localeIdentifier(for language: String, available: [String],
                                 preferredLanguages: [String]) -> String {
        guard language == system else { return available.contains(language) ? language : english }

        return Bundle.preferredLocalizations(from: available, forPreferences: preferredLanguages)
            .first ?? english
    }
}

struct InterfaceLocalization {
    let locale: Locale
    private let bundle: Bundle
    private let englishBundle: Bundle

    init(language: String, bundle: Bundle = .main,
         preferredLanguages: [String] = Locale.preferredLanguages) {
        let translations = InterfaceLanguage.translationBundle(in: bundle)
        let identifier = InterfaceLanguage.localeIdentifier(
            for: language, available: InterfaceLanguage.available(in: bundle),
            preferredLanguages: preferredLanguages
        )
        englishBundle = Self.localizedBundle(for: InterfaceLanguage.english, in: translations) ?? translations

        if let localizedBundle = Self.localizedBundle(for: identifier, in: translations) {
            self.bundle = localizedBundle
            locale = Locale(identifier: identifier)
        } else {
            self.bundle = englishBundle
            locale = Locale(identifier: InterfaceLanguage.english)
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
    static let defaultValue = InterfaceLocalization(language: InterfaceLanguage.system)
}

extension EnvironmentValues {
    var interfaceLocalization: InterfaceLocalization {
        get { self[InterfaceLocalizationKey.self] }
        set { self[InterfaceLocalizationKey.self] = newValue }
    }
}
