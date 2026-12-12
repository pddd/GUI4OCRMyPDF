//
//  GUI4OCRMyPDFTests.swift
//  GUI4OCRMyPDFTests
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import XCTest
@testable import GUI4OCRMyPDF

final class GUI4OCRMyPDFTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testSystemDefaultUsesSupportedLanguageOrEnglishFallback() {
        XCTAssertEqual(InterfaceLanguage.system.localeIdentifier(preferredLanguages: ["de-DE"]), "de")
        XCTAssertEqual(InterfaceLanguage.system.localeIdentifier(preferredLanguages: ["pt-BR"]), "pt-BR")
        XCTAssertEqual(InterfaceLanguage.system.localeIdentifier(preferredLanguages: ["fr-FR", "de-DE"]), "de")
        XCTAssertEqual(InterfaceLanguage.system.localeIdentifier(preferredLanguages: ["fr-FR"]), "en")
        XCTAssertEqual(InterfaceLanguage.system.localeIdentifier(preferredLanguages: []), "en")
    }

    func testExplicitInterfaceLanguageOverridesSystemLanguage() {
        let languages: [(InterfaceLanguage, String, String)] = [
            (.english, "Interface Language", "English"),
            (.german, "Oberflächensprache", "Englisch"),
            (.brazilianPortuguese, "Idioma da interface", "Inglês"),
        ]

        for (language, interfaceLabel, englishName) in languages {
            let localization = InterfaceLocalization(language: language, preferredLanguages: ["fr-FR"])
            XCTAssertEqual(localization.locale.identifier, language.rawValue)
            XCTAssertEqual(localization.string("Interface Language"), interfaceLabel)
            XCTAssertEqual(localization.string("English"), englishName)
        }
    }

    func testStoredPDFLanguagesKeepTheirCommandCodesAcrossInterfaceLanguages() throws {
        let options = try XCTUnwrap(OCRLanguageOptions(rawValue: #"["eng","pol","nld"]"#))
        let expectedNames: [(InterfaceLanguage, [String])] = [
            (.english, ["English", "Polish", "Dutch"]),
            (.german, ["Englisch", "Polnisch", "Niederländisch"]),
            (.brazilianPortuguese, ["Inglês", "Polonês", "Neerlandês"]),
        ]

        for (language, names) in expectedNames {
            let localization = InterfaceLocalization(language: language)
            let localizedNames = try options.selected.map { code in
                localization.string(try XCTUnwrap(OCRLanguageOptions.languageNames[code]))
            }
            XCTAssertEqual(localizedNames, names)
            XCTAssertEqual(options.joinSelectedLanguagesForCommandArgs(), "eng+pol+nld")
        }
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }

}
