//
//  Languages.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 22.12.22.
//

import Foundation

struct OCRLanguageOptions {
    init(selected: [String] = [], fallback: [String] = []) {
        self.selected = selected
        self.fallback = selected.isEmpty ? fallback : selected
    }

    var selected: [String] = [] {
        didSet {
            if !selected.isEmpty {
                fallback = selected
            }
        }
    }
    private(set) var fallback: [String] = []

    func summary(detectedLanguages: [String] = [], localization: InterfaceLocalization = InterfaceLocalization(language: InterfaceLanguage.system)) -> String {
        switch selected.count {
        case 0:
            return Self.autoDetectTitle(detectedLanguages, localization: localization)
        case 1...2:
            return OCRLanguageCatalog.formattedNames(for: selected, locale: localization.locale)
        default:
            return String(format: localization.string("%lld selected"), selected.count)
        }
    }

    static func autoDetectTitle(_ languages: [String], localization: InterfaceLocalization = InterfaceLocalization(language: InterfaceLanguage.system)) -> String {
        guard !languages.isEmpty else { return localization.string("Auto-detect") }
        return String(format: localization.string("Auto-detect (%@)"),
                      OCRLanguageCatalog.formattedNames(for: languages, locale: localization.locale))
    }
}

struct OCRLanguageCatalog {
    static let displayLocale: Locale = {
        let bundle = Bundle.main
        // An empty localization directory can be preferred even when the UI falls back to English.
        let directory = bundle.url(forResource: "Localizable", withExtension: "strings")?
            .deletingLastPathComponent()
        if let directory, directory.pathExtension == "lproj" {
            return Locale(identifier: directory.deletingPathExtension().lastPathComponent)
        }
        return Locale(identifier: bundle.developmentLocalization ?? "en")
    }()
    static let installationGuide = URL(
        string: "https://ocrmypdf.readthedocs.io/en/stable/installation.html#installing-with-homebrew-macos-and-linux"
    )!

    static func formattedNames(for codes: [String], locale: Locale = displayLocale) -> String {
        let names = codes.map { name(for: $0, locale: locale) }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }

    // Recognition models in tessdata_fast 4.1.0, including the models shipped
    // separately by the base Tesseract package.
    // https://github.com/tesseract-ocr/tessdata_fast/tree/4.1.0
    private static let languageCodes = """
        afr amh ara asm aze aze_cyrl bel ben bod bos bre bul cat ceb ces chi_sim chi_sim_vert
        chi_tra chi_tra_vert chr cos cym dan deu div dzo ell eng enm epo est eus fao fas fil
        fin fra frk frm fry gla gle glg grc guj hat heb hin hrv hun hye iku ind isl ita ita_old
        jav jpn jpn_vert kan kat kat_old kaz khm kir kmr kor kor_vert lao lat lav lit ltz mal
        mar mkd mlt mon mri msa mya nep nld nor oci ori pan pol por pus que ron rus san sin slk
        slv snd spa spa_old sqi srp srp_latn sun swa swe syr tam tat tel tgk tha tir ton tur
        uig ukr urd uzb uzb_cyrl vie yid yor
        """

    private static let scriptIdentifiers = [
        "Arabic": "Arab", "Armenian": "Armn", "Bengali": "Beng", "Canadian_Aboriginal": "Cans",
        "Cherokee": "Cher", "Cyrillic": "Cyrl", "Devanagari": "Deva", "Ethiopic": "Ethi",
        "Fraktur": "Latf", "Georgian": "Geor", "Greek": "Grek", "Gujarati": "Gujr",
        "Gurmukhi": "Guru", "HanS": "Hans", "HanT": "Hant", "Hangul": "Hang", "Hebrew": "Hebr",
        "Japanese": "Jpan", "Kannada": "Knda", "Khmer": "Khmr", "Lao": "Laoo", "Latin": "Latn",
        "Malayalam": "Mlym", "Myanmar": "Mymr", "Oriya": "Orya", "Sinhala": "Sinh",
        "Syriac": "Syrc", "Tamil": "Taml", "Telugu": "Telu", "Thaana": "Thaa", "Thai": "Thai",
        "Tibetan": "Tibt", "Vietnamese": "vi",
    ]

    // Tesseract model aliases that need a language-and-script identifier.
    private static let languageIdentifiers = [
        "aze_cyrl": "az-Cyrl", "chi_sim": "zh-Hans", "chi_tra": "zh-Hant",
        "deu_latf": "de-Latf", "frk": "de-Latf", "srp_latn": "sr-Latn", "uzb_cyrl": "uz-Cyrl",
    ]

    private static let officialCodes = Set(
        languageCodes.split(whereSeparator: \.isWhitespace).map(String.init)
        + scriptIdentifiers.keys.map { "script/\($0)" }
        + ["HanS", "HanT", "Hangul", "Japanese"].map { "script/\($0)_vert" }
    )

    static let internalCodes: Set<String> = ["osd", "equ"]

    struct Entry: Identifiable {
        var id: String { code }
        let code: String
        let name: String

        func matches(_ query: String) -> Bool {
            query.isEmpty || name.localizedStandardContains(query) || code.localizedStandardContains(query)
        }
    }

    static func entries(installed: Set<String>, selected: [String], locale: Locale = displayLocale) -> [Entry] {
        officialCodes.union(installed).union(selected).subtracting(internalCodes)
            .map { Entry(code: $0, name: name(for: $0, locale: locale)) }
            .sorted {
                let order = $0.name.compare($1.name, options: [.caseInsensitive, .numeric], locale: locale)
                return order == .orderedSame ? $0.code < $1.code : order == .orderedAscending
            }
    }

    static func name(for code: String, locale: Locale = displayLocale) -> String {
        let localization = InterfaceLocalization(language: locale.identifier)
        let establishedNames = ["eng": "English", "deu": "German", "pol": "Polish", "nld": "Dutch"]
        if let key = establishedNames[code] {
            return localization.string(key)
        }
        let isVertical = code.hasSuffix("_vert")
        let model = isVertical ? String(code.dropLast("_vert".count)) : code
        let label: String

        if model.hasPrefix("script/") {
            let script = String(model.dropFirst("script/".count))
            let name = scriptIdentifiers[script].flatMap {
                locale.localizedString(forScriptCode: $0) ?? locale.localizedString(forLanguageCode: $0)
            } ?? script.replacingOccurrences(of: "_", with: " ")
            let capitalized = name.capitalized(with: locale)
            label = String(format: localization.string("%@ (Script)"), capitalized)
        } else {
            let isOld = model.hasSuffix("_old")
            let base = isOld ? String(model.dropLast("_old".count)) : model
            let identifier = languageIdentifiers[base] ?? base
            guard let name = locale.localizedString(forIdentifier: identifier) else { return code }
            let capitalized = name.capitalized(with: locale)
            label = isOld
                ? String(format: localization.string("%@ (Old)"), capitalized)
                : capitalized
        }

        return isVertical
            ? String(format: localization.string("%@ (Vertical)"), label)
            : label
    }
}
