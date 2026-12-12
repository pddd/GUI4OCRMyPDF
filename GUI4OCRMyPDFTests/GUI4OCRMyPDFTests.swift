//
//  GUI4OCRMyPDFTests.swift
//  GUI4OCRMyPDFTests
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import Combine
import CoreText
import PDFKit
import XCTest
@testable import GUI4OCRMyPDF

final class GUI4OCRMyPDFTests: XCTestCase {
    @MainActor
    func testLanguageSelectionAndFallbackPersistAcrossSessions() throws {
        let suite = "GUI4OCRMyPDFTests.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(#"["por"]"#, forKey: "OCRLanguageOptions")
        let task = OCRTask(preferences: preferences)
        XCTAssertEqual(task.languageOptions.selected, ["por"])
        task.languageOptions.selected = ["por", "eng"]
        XCTAssertEqual(OCRTask(preferences: preferences).languageOptions.selected, ["por", "eng"])
        task.languageOptions.selected.removeAll()
        let restored = OCRTask(preferences: preferences)
        XCTAssertTrue(restored.languageOptions.selected.isEmpty)
        XCTAssertEqual(restored.languageOptions.fallback, ["por", "eng"])
        restored.languageOptions = OCRLanguageOptions()
        XCTAssertTrue(OCRTask(preferences: preferences).languageOptions.fallback.isEmpty)
    }

    func testAutoDetectSummaryShowsAllDetectedLanguages() {
        let options = OCRLanguageOptions()
        for language in ["en", "de", "pt-BR"] {
            let localization = InterfaceLocalization(language: language)
            let english = OCRLanguageCatalog.name(for: "eng", locale: localization.locale)
            let portuguese = OCRLanguageCatalog.name(for: "por", locale: localization.locale)
            let summary = options.summary(detectedLanguages: ["eng", "por"], localization: localization)
            XCTAssertTrue(summary.contains(english))
            XCTAssertTrue(summary.contains(portuguese))
            XCTAssertFalse(options.summary(localization: localization).contains(english))
        }
    }

    func testOCRLanguageSummaryFollowsInterfaceLanguage() {
        let german = InterfaceLocalization(language: "de")
        let portuguese = InterfaceLocalization(language: "pt-BR")
        XCTAssertEqual(OCRLanguageOptions().summary(localization: german), "Automatisch erkennen")
        XCTAssertEqual(OCRLanguageOptions(selected: ["nld"]).summary(localization: portuguese), "Neerlandês")
        XCTAssertEqual(OCRLanguageOptions(selected: ["eng", "deu", "pol"]).summary(localization: german),
                       "3 ausgewählt")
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

    func testStoredPDFLanguagesKeepTheirCommandCodesAcrossInterfaceLanguages() {
        let options = OCRLanguageOptions(selected: ["eng", "pol", "nld"])
        let expectedNames: [(String, [String])] = [
            ("en", ["English", "Polish", "Dutch"]),
            ("de", ["Englisch", "Polnisch", "Niederländisch"]),
            ("pt-BR", ["Inglês", "Polonês", "Neerlandês"]),
        ]

        for (language, names) in expectedNames {
            let localization = InterfaceLocalization(language: language)
            let localizedNames = options.selected.map { OCRLanguageCatalog.name(for: $0, locale: localization.locale) }
            XCTAssertEqual(localizedNames, names)
            XCTAssertEqual(options.selected.joined(separator: "+"), "eng+pol+nld")
        }
    }

    func testDiscoversNewTranslationAndFallsBackForMissingStrings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let translations = root.appendingPathComponent("Translations")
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

    func testInventoryAndCatalogIncludeManualAndCustomPacks() throws {
        let initial = try Shell.parseInstalledLanguages("""
            List of available languages in "/some (custom) path/" (7):
            eng
            osd
            equ
            script/Latin
            custom/modern-font
            custom/edição
            unavailable+combined
            """)
        XCTAssertEqual(initial, ["eng", "script/Latin", "custom/modern-font", "custom/edição"])

        let refreshed = try Shell.parseInstalledLanguages("List of available languages (2):\npor\nscript/Latin\n")
        XCTAssertEqual(refreshed, ["por", "script/Latin"])
        XCTAssertThrowsError(try Shell.parseInstalledLanguages("Error opening data file\nList of available languages (0):"))
        XCTAssertThrowsError(try Shell.parseInstalledLanguages("List of available languages (2):\neng"))
        XCTAssertThrowsError(try Shell.parseInstalledLanguages("unexpected output"))

        let entries = OCRLanguageCatalog.entries(installed: initial, selected: ["custom_old"])
        let codes = Set(entries.map(\.code))
        XCTAssertTrue(["por", "script/HanS_vert", "custom/modern-font", "custom_old"].allSatisfy(codes.contains))
        XCTAssertTrue(codes.isDisjoint(with: ["osd", "equ"]))

        let portuguese = try XCTUnwrap(entries.first { $0.code == "por" })
        XCTAssertTrue(portuguese.matches("PoR"))
        XCTAssertTrue(portuguese.matches(portuguese.name.lowercased()))
        XCTAssertNotEqual(portuguese.name, portuguese.code)
        XCTAssertFalse(portuguese.matches("does not exist"))
    }

    func testManualSelectionIdentifiesMissingPacksInSelectionOrder() throws {
        let requested = ["por", "eng", "fra"]
        XCTAssertNoThrow(try OCRLanguageDetection.validatePacks(requested, installed: ["eng", "por", "fra"]))

        do {
            try OCRLanguageDetection.validatePacks(requested, installed: ["eng"])
            XCTFail("The missing pack should stop the job before OCR")
        } catch OCRFailure.missingLanguagePacks(let codes) {
            XCTAssertEqual(codes, ["por", "fra"])
        }
    }

    func testLanguageNamesUseLocalizedModelVariants() {
        let english = Locale(identifier: "en")
        let german = Locale(identifier: "de")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "vie", locale: english), "Vietnamese")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "script/Vietnamese", locale: english), "Vietnamese (Script)")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "ita_old", locale: english), "Italian (Old)")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "enm", locale: english), "Middle English")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "goh", locale: german), "Althochdeutsch")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "ita_old", locale: german), "Italienisch (Alt)")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "script/Vietnamese", locale: german), "Vietnamesisch (Schrift)")
        XCTAssertEqual(OCRLanguageCatalog.name(for: "frk", locale: german),
                       OCRLanguageCatalog.name(for: "deu_latf", locale: german))
        XCTAssertTrue(OCRLanguageCatalog.name(for: "frk", locale: german).hasPrefix("Deutsch"))
        XCTAssertEqual(OCRLanguageCatalog.name(for: "custom/edição", locale: german), "custom/edição")
    }

    func testProgressEventsHandleUnknownTotalsAndMalformedOutput() throws {
        let event = try XCTUnwrap(Shell.ProgressEvent.parse(
            #"@@GUI4OCR {"kind":"update","stage":"OCR","unit":"page","current":1,"total":4}"#
        ))
        XCTAssertEqual(event.stage, "OCR")
        XCTAssertEqual(event.fraction, 0.25)
        XCTAssertEqual(event.pageCounts?.completed, 1)
        XCTAssertEqual(event.pageCounts?.total, 4)
        let unknown = try XCTUnwrap(Shell.ProgressEvent.parse(
            #"@@GUI4OCR {"kind":"start","stage":"OCR","unit":"page","current":0,"total":null}"#
        ))
        XCTAssertNil(unknown.fraction)
        XCTAssertNil(unknown.pageCounts)
        XCTAssertNil(Shell.ProgressEvent.parse("@@GUI4OCR invalid"))
        XCTAssertNil(Shell.ProgressEvent.parse("OCR output"))
    }

    func testPageCountsReportOnlyWholeCompletedPages() throws {
        let update = try XCTUnwrap(Shell.ProgressEvent.parse(
            #"@@GUI4OCR {"kind":"update","stage":"OCR","unit":"page","current":156.5,"total":776}"#
        ))
        XCTAssertEqual(update.pageCounts?.completed, 156)
        XCTAssertEqual(update.pageCounts?.total, 776)
        let percentage = try XCTUnwrap(Shell.ProgressEvent.parse(
            #"@@GUI4OCR {"kind":"update","stage":"Linearizing","unit":"%","current":50,"total":100}"#
        ))
        XCTAssertNil(percentage.pageCounts)
    }

    @MainActor
    func testOCRProgressPluginReportsRealEvents() async throws {
        guard let installed = try? await Shell.installedLanguages(), installed.contains("eng") else {
            throw XCTSkip("This integration test requires the English Tesseract pack")
        }
        let source = try makeImagePDF([english, english])
        let destination = source.deletingLastPathComponent().appending(path: "progress.pdf")
        var events: [Shell.ProgressEvent] = []
        var output = ""
        do {
            try await Shell.executeOCR(
                ocrArgs: ["-l", "eng", "--jobs", "2", "--output-type", "pdf", "--optimize", "0", source.path, destination.path],
                progress: { events.append($0) },
                output: { output += $0 }
            )
        } catch OCRFailure.commandFailed(127) {
            throw XCTSkip("This integration test requires OCRmyPDF")
        }
        let ocr = events.filter { $0.stage == "OCR" }
        XCTAssertTrue(ocr.contains { $0.kind == "update" && $0.pageCounts?.completed == 2 })
        XCTAssertTrue(events.contains { $0.stage == "OCR" && $0.kind == "end" })
        XCTAssertFalse(output.contains("@@GUI4OCR"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
    }

    func testSamplingIncludesFirstAndLastPages() {
        XCTAssertEqual(OCRLanguageDetection.samplePageIndices(pageCount: 1), [0])
        XCTAssertEqual(OCRLanguageDetection.samplePageIndices(pageCount: 4), [0, 1, 3])
        XCTAssertEqual(OCRLanguageDetection.samplePageIndices(pageCount: 12), [0, 5, 11])
    }

    func testAutoDetectsEnglishAndPortugueseFromImageOnlyPages() async throws {
        let single = try makeImagePDF([english])
        let bilingual = try makeImagePDF([portuguese, english, portuguese])
        for source in [single, bilingual] {
            let document = try XCTUnwrap(PDFDocument(url: source))
            XCTAssertTrue(document.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        }

        let singleLanguage = try await OCRLanguageDetection.detectLanguages(in: single)
        let mixedLanguages = try await OCRLanguageDetection.detectLanguages(in: bilingual)
        XCTAssertEqual(singleLanguage, ["eng"])
        XCTAssertEqual(mixedLanguages, ["por", "eng"])

        do {
            try OCRLanguageDetection.validatePacks(mixedLanguages, installed: ["eng"])
            XCTFail("Auto-detect should report the missing Portuguese pack")
        } catch OCRFailure.missingLanguagePacks(let codes) {
            XCTAssertEqual(codes, ["por"])
        }
    }

    func testAutoDetectionTriesMorePagesWhenPrimarySampleIsInconclusive() async throws {
        let source = try makeImagePDF([[], portuguese, [], english, []])
        let languages = try await OCRLanguageDetection.detectLanguages(in: source)
        XCTAssertEqual(languages, ["por", "eng"])
    }

    @MainActor
    func testAutoDetectionShowsProgressAndAsksForManualChoiceOnShortScans() async throws {
        let source = try makeImagePDF([[], ["SOS"]])
        let suite = "GUI4OCRMyPDFTests.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let task = OCRTask(preferences: preferences)
        var stages: [OCRTask.Stage] = []
        var pages: [Int] = []
        let observation = task.$stage.sink { stages.append($0) }
        let progressObservation = task.$detectionPage.sink { progress in
            if let progress {
                pages.append(progress.page)
                XCTAssertEqual(progress.total, 2)
            }
        }
        defer {
            observation.cancel()
            progressObservation.cancel()
        }

        do {
            try await task.runOcr(pdfSourceUrl: source)
            XCTFail("A short or empty sample should require a manual choice")
        } catch OCRFailure.languageUndetermined {
            XCTAssertTrue(OCRFailure.languageUndetermined.canChooseLanguages)
        }
        XCTAssertEqual(stages, [.preparingPDF, .detectingLanguages])
        XCTAssertEqual(pages, [1, 2])
    }

    @MainActor
    func testAutoDetectionUsesSessionFallbackWhenSampleIsInconclusive() async throws {
        guard let installed = try? await Shell.installedLanguages(), installed.contains("eng") else {
            throw XCTSkip("This integration test requires the English Tesseract pack")
        }
        let source = try makeImagePDF([["SOS"]])
        let suite = "GUI4OCRMyPDFTests.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(false, forKey: "outputPDFA")
        preferences.set("en", forKey: "interfaceLanguage")
        let task = OCRTask(preferences: preferences)
        let languages = ["eng"]
        task.languageOptions.selected = languages
        task.languageOptions.selected.removeAll()

        let destination: URL
        do {
            destination = try await task.runOcr(pdfSourceUrl: source)
        } catch OCRFailure.commandFailed(127) {
            throw XCTSkip("This integration test requires OCRmyPDF")
        }
        let names = OCRLanguageCatalog.formattedNames(for: languages, locale: Locale(identifier: "en"))
        XCTAssertTrue(task.output.contains("Auto-detect could not identify the document language. Using \(names)."))
        XCTAssertTrue(task.detectedLanguages.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
    }

    @MainActor
    func testOCRmyPDFRecognizesAnImageOnlyScanWithInstalledPacks() async throws {
        guard let installed = try? await Shell.installedLanguages(),
              installed.isSuperset(of: ["eng", "por"]) else {
            throw XCTSkip("This integration test requires Tesseract with English and Portuguese installed")
        }
        let source = try makeImagePDF([english, portuguese])
        let target = source.deletingLastPathComponent().appending(path: "Scan's OCR result.pdf")
        let codes = try await OCRLanguageDetection.detectLanguages(in: source)
        try OCRLanguageDetection.validatePacks(codes, installed: installed)
        let arguments = ["-l", codes.joined(separator: "+"), "--output-type", "pdf", "--optimize", "0"]
            + [source.path, target.path]
        var output = ""
        do {
            try await Shell.executeOCR(ocrArgs: arguments) { output.append($0) }
        } catch OCRFailure.commandFailed(127) {
            throw XCTSkip("This integration test requires OCRmyPDF")
        } catch {
            XCTFail("OCRmyPDF failed: \(output)")
            throw error
        }

        let result = try XCTUnwrap(PDFDocument(url: target))
        XCTAssertTrue(result.page(at: 0)?.string?.contains("garden") == true)
        XCTAssertTrue(result.page(at: 1)?.string?.contains("biblioteca") == true)
    }

    private let english = [
        "The old garden was quiet in the morning.",
        "Children played near the school while their",
        "parents waited for the afternoon bus.",
        "We walked along the river and watched the birds.",
    ]

    private let portuguese = [
        "A biblioteca da cidade recebeu muitos livros.",
        "As crianças chegaram cedo para ouvir histórias.",
        "Depois, os professores prepararam atividades",
        "para todos os alunos durante a tarde.",
    ]

    private func makeImagePDF(_ pages: [[String]]) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }

        let url = directory.appending(path: "Language scan.pdf")
        var page = CGRect(x: 0, y: 0, width: 480, height: 300)
        let pdf = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &page, nil))
        for lines in pages {
            let bitmap = try XCTUnwrap(CGContext(
                data: nil, width: 960, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))
            bitmap.setFillColor(gray: 1, alpha: 1)
            bitmap.fill(CGRect(x: 0, y: 0, width: 960, height: 600))
            let attributes = [NSAttributedString.Key.font: CTFontCreateWithName("Helvetica" as CFString, 35, nil)]
            for (index, line) in lines.enumerated() {
                let text = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes))
                bitmap.textPosition = CGPoint(x: 50, y: 500 - index * 65)
                CTLineDraw(text, bitmap)
            }

            let image = try XCTUnwrap(bitmap.makeImage())
            pdf.beginPDFPage(nil)
            pdf.draw(image, in: page)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return url
    }
}
