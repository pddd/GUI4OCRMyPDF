//
//  GUI4OCRMyPDFTests.swift
//  GUI4OCRMyPDFTests
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import XCTest
import AppKit
@testable import GUI4OCRMyPDF

final class GUI4OCRMyPDFTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testSystemDefaultUsesSupportedLanguageOrEnglishFallback() {
        let available = ["en", "de", "pt-BR"]
        func resolve(_ preferred: [String]) -> String {
            InterfaceLanguage.localeIdentifier(for: InterfaceLanguage.system, available: available,
                                               preferredLanguages: preferred)
        }
        XCTAssertEqual(resolve(["de-DE"]), "de")
        XCTAssertEqual(resolve(["pt-BR"]), "pt-BR")
        XCTAssertEqual(resolve(["fr-FR", "de-DE"]), "de")
        XCTAssertEqual(resolve(["fr-FR"]), "en")
        XCTAssertEqual(resolve([]), "en")
    }

    func testExplicitInterfaceLanguageOverridesSystemLanguage() {
        let languages: [(String, String, String)] = [
            ("en", "Interface Language", "English"),
            ("de", "Oberflächensprache", "Englisch"),
            ("pt-BR", "Idioma da interface", "Inglês"),
        ]

        for (language, interfaceLabel, englishName) in languages {
            let localization = InterfaceLocalization(language: language, preferredLanguages: ["fr-FR"])
            XCTAssertEqual(localization.locale.identifier, language)
            XCTAssertEqual(localization.string("Interface Language"), interfaceLabel)
            XCTAssertEqual(localization.string("English"), englishName)
        }
    }

    func testStoredPDFLanguagesKeepTheirCommandCodesAcrossInterfaceLanguages() throws {
        let options = try XCTUnwrap(OCRLanguageOptions(rawValue: #"["eng","pol","nld"]"#))
        let expectedNames: [(String, [String])] = [
            ("en", ["English", "Polish", "Dutch"]),
            ("de", ["Englisch", "Polnisch", "Niederländisch"]),
            ("pt-BR", ["Inglês", "Polonês", "Neerlandês"]),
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

    @MainActor
    func testOCRServiceAcceptsMultiplePDFSelections() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        let paths = ["/tmp/first.pdf", "/tmp/second.PDF"]
        pasteboard.writeObjects(paths.map { NSURL(fileURLWithPath: $0) })

        let urls = try XCTUnwrap(OCRServiceProvider.selectedPDFURLs(from: pasteboard))
        XCTAssertEqual(urls.map(\.path), paths)
    }

    @MainActor
    func testOCRServiceRejectsSelectionsContainingNonPDFs() {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.writeObjects(["/tmp/document.pdf", "/tmp/image.png"].map { NSURL(fileURLWithPath: $0) })

        XCTAssertNil(OCRServiceProvider.selectedPDFURLs(from: pasteboard))
    }

    @MainActor
    func testOCRServiceReportsInvalidSelectionWithNoUserData() {
        let pasteboard = NSPasteboard.withUniqueName()
        var error: NSString?
        OCRServiceProvider().ocrPDF(pasteboard, userData: nil, error: &error)
        XCTAssertNotNil(error)
    }

    @MainActor
    func testOCRServiceReopensClosedMainWindowWhenAlreadyRunning() {
        let provider = OCRServiceProvider()
        provider.ocrTask.lockedSettings = true
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.writeObjects([NSURL(fileURLWithPath: "/tmp/document.pdf")])
        var error: NSString?
        var reopened = false
        provider.openMainWindow = { reopened = true }

        provider.ocrPDF(pasteboard, userData: nil, error: &error)

        XCTAssertTrue(reopened)
        XCTAssertNotNil(error)
    }

    @MainActor
    func testOCRServicePresentsWindowCreatedAfterRequest() {
        let provider = OCRServiceProvider()
        provider.ocrTask.lockedSettings = true
        provider.openMainWindow = {}
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.writeObjects([NSURL(fileURLWithPath: "/tmp/document.pdf")])
        var error: NSString?
        provider.ocrPDF(pasteboard, userData: nil, error: &error)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        provider.mainWindowDidAppear(window)
        XCTAssertTrue(window.isVisible)
        XCTAssertNotNil(error)
    }

    @MainActor
    func testOCRServiceCreatesWindowWhenLaunchedWithoutScene() throws {
        let provider = OCRServiceProvider()
        provider.ocrTask.lockedSettings = true
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.writeObjects([NSURL(fileURLWithPath: "/tmp/document.pdf")])
        let existingWindows = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
        var error: NSString?

        provider.ocrPDF(pasteboard, userData: nil, error: &error)

        let window = try XCTUnwrap(NSApplication.shared.windows.first {
            !existingWindows.contains(ObjectIdentifier($0)) && $0.isVisible
        })
        defer { window.close() }
        XCTAssertNotNil(error)
    }

    @MainActor
    func testOCRServiceReusesVisibleMainWindow() {
        let provider = OCRServiceProvider()
        provider.ocrTask.lockedSettings = true
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.orderFront(nil)
        provider.mainWindowDidAppear(window)
        var reopened = false
        provider.openMainWindow = { reopened = true }
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.writeObjects([NSURL(fileURLWithPath: "/tmp/document.pdf")])
        var error: NSString?

        provider.ocrPDF(pasteboard, userData: nil, error: &error)

        XCTAssertFalse(reopened)
        XCTAssertTrue(window.isVisible)
        XCTAssertNotNil(error)
    }

    func testFinderServiceNameIsLocalizedInAppBundle() throws {
        for (language, expected) in [
            ("en", "OCR Selected PDF"),
            ("pt-BR", "Aplicar OCR aos PDFs selecionados"),
            ("de", "Ausgewählte PDFs mit OCR verarbeiten"),
        ] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            XCTAssertEqual(bundle.localizedString(forKey: "OCR Selected PDF", value: nil, table: "ServicesMenu"), expected)
        }
    }

    func testDiscoversNewTranslationAndFallsBackForMissingStrings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let translations = root
        for (language, strings) in [
            ("en", #""Greeting" = "Hello"; "Fallback" = "English";"#),
            ("fr", #""Greeting" = "Bonjour";"#),
            ("Base", #""Greeting" = "Base";"#),
        ] {
            let directory = translations.appendingPathComponent("\(language).lproj")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try strings.write(to: directory.appendingPathComponent("Localizable.strings"),
                              atomically: true, encoding: .utf8)
        }
        try FileManager.default.createDirectory(at: translations.appendingPathComponent("es.lproj"),
                                                withIntermediateDirectories: true)
        let bundle = try XCTUnwrap(Bundle(url: root))
        XCTAssertEqual(Set(InterfaceLanguage.available(in: bundle)), Set(["en", "fr"]))
        XCTAssertEqual(InterfaceLanguage.menuTitle(for: "fr"), "Français")

        let automatic = InterfaceLocalization(language: InterfaceLanguage.system, bundle: bundle,
                                              preferredLanguages: ["fr-FR"])
        XCTAssertEqual(automatic.locale.identifier, "fr")
        XCTAssertEqual(automatic.string("Greeting"), "Bonjour")
        XCTAssertEqual(automatic.string("Fallback"), "English")
        let explicit = InterfaceLocalization(language: "fr", bundle: bundle, preferredLanguages: ["en"])
        XCTAssertEqual(explicit.string("Greeting"), "Bonjour")
        let unavailable = InterfaceLocalization(language: "es", bundle: bundle, preferredLanguages: ["fr"])
        XCTAssertEqual(unavailable.locale.identifier, "en")
        XCTAssertEqual(unavailable.string("Greeting"), "Hello")
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }

}
