//
//  GUI4OCRMyPDFUITests.swift
//  GUI4OCRMyPDFUITests
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import CoreText
import XCTest

final class GUI4OCRMyPDFUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testHelpMenuShowsUpdateConfirmationWithAutomaticChecksOff() throws {
        let app = XCUIApplication()
        try isolatePreferences(for: app)
        app.launchArguments += ["-AppleLanguages", "(en)"]
        app.launchEnvironment["GUI4OCR_UI_TEST_UPDATE_RELEASE"] = "1"
        let suite = try XCTUnwrap(app.launchEnvironment["GUI4OCR_UI_TEST_PREFERENCES"])
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        preferences.set("en", forKey: "interfaceLanguage")
        preferences.set(false, forKey: "GitHubReleaseUpdater.automaticallyChecks")

        app.launch()
        let help = app.menuBars.menuBarItems["Help"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.click()
        let automatic = help.menuItems["Automatically Check for Updates"]
        let check = help.menuItems["Check for Updates…"]
        XCTAssertTrue(automatic.exists)
        XCTAssertTrue(check.isEnabled)
        XCTAssertLessThan(automatic.frame.minY, check.frame.minY)
        check.click()

        let alert = app.dialogs.firstMatch
        let later = alert.buttons["Later"]
        XCTAssertTrue(later.waitForExistence(timeout: 8))
        XCTAssertTrue(alert.buttons["Update"].exists)
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", "99.0.0", "99.0.0")).firstMatch.exists)
        later.click()
        XCTAssertFalse(later.exists)
    }

    func testLanguagePickerOpensAndSearchesInBothWindows() throws {
        let app = XCUIApplication()
        try isolatePreferences(for: app)
        app.launch()

        let mainWindow = app.windows.firstMatch
        XCTAssertTrue(mainWindow.waitForExistence(timeout: 5))
        let frame = mainWindow.frame
        let lowerRight = mainWindow.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            .withOffset(CGVector(dx: -3, dy: -3))
        let smaller = lowerRight.withOffset(CGVector(
            dx: -max(0, frame.width - 400),
            dy: -max(0, frame.height - 540)
        ))
        app.activate()
        lowerRight.click(forDuration: 0.1, thenDragTo: smaller)
        XCTAssertLessThanOrEqual(mainWindow.frame.width, 411)
        checkLanguagePicker(in: mainWindow, app: app)

        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows.containing(.any, identifier: "ocr-settings-panel").firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), app.debugDescription)
        checkLanguagePicker(in: settings, app: app)
    }

    func testLanguagePacksAreCheckedAgainWhenPickerReopens() throws {
        let directory = try makeLanguagePackDirectory()
        // Tesseract lists packs by filename without loading their model data.
        try Data().write(to: directory.appending(path: "refresh_test_first.traineddata"))

        let app = XCUIApplication()
        app.launchEnvironment["TESSDATA_PREFIX"] = directory.path
        try isolatePreferences(for: app)
        app.launch()

        let picker = app.windows.firstMatch.buttons["ocr-language-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let initialSummary = try XCTUnwrap(picker.value as? String)
        picker.click()
        XCTAssertEqual(app.buttons["ocr-language-auto"].label, initialSummary)
        let search = app.textFields["ocr-language-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("por")
        let portuguese = app.checkBoxes["ocr-language-por"]
        XCTAssertTrue(portuguese.waitForExistence(timeout: 5))
        XCTAssertFalse(portuguese.label.isEmpty)
        search.typeKey("a", modifierFlags: .command)
        search.typeText("refresh_test")
        XCTAssertTrue(app.checkBoxes["ocr-language-refresh_test_first"].waitForExistence(timeout: 5))
        let addedPack = app.checkBoxes["ocr-language-refresh_test_added"]
        XCTAssertFalse(addedPack.exists)

        search.typeKey("a", modifierFlags: .command)
        search.typeText("ita_old")
        let oldItalian = app.checkBoxes["ocr-language-ita_old"]
        XCTAssertTrue(oldItalian.waitForExistence(timeout: 5))
        XCTAssertFalse(oldItalian.label.isEmpty)
        let badge = app.staticTexts["ocr-language-unavailable-ita_old"].firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        let isAlreadySelected = String(describing: oldItalian.value ?? "") == "1"
        XCTAssertEqual(oldItalian.isEnabled, isAlreadySelected)
        XCTAssertFalse(app.descendants(matching: .any)["ocr-language-missing-warning"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["ocr-language-install-help"].firstMatch.exists)
        app.buttons["ocr-language-done"].click()

        try Data().write(to: directory.appending(path: "refresh_test_added.traineddata"))
        try Data().write(to: directory.appending(path: "ita_old.traineddata"))
        picker.click()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeKey("a", modifierFlags: .command)
        search.typeText("refresh_test")
        XCTAssertTrue(addedPack.waitForExistence(timeout: 5))
        search.typeKey("a", modifierFlags: .command)
        search.typeText("ita_old")
        XCTAssertTrue(oldItalian.waitForExistence(timeout: 5))
        XCTAssertTrue(oldItalian.isEnabled)
        XCTAssertFalse(badge.exists)
    }

    func testManualSelectionIsSharedAndPersistsAfterRelaunch() throws {
        let directory = try makeLanguagePackDirectory()
        let pack = directory.appending(path: "eng.traineddata")
        try Data().write(to: pack)

        let app = XCUIApplication()
        app.launchEnvironment["TESSDATA_PREFIX"] = directory.path
        try isolatePreferences(for: app)
        app.launch()
        let picker = app.windows.firstMatch.buttons["ocr-language-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.click()
        let search = app.textFields["ocr-language-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("eng")
        let english = app.checkBoxes["ocr-language-eng"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: english)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        let englishName = english.label
        XCTAssertFalse(englishName.isEmpty)
        english.click()
        app.buttons["ocr-language-done"].click()
        XCTAssertEqual(picker.value as? String, englishName)

        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows.containing(.any, identifier: "ocr-settings-panel").firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertEqual(settings.buttons["ocr-language-picker"].value as? String, englishName)

        app.launch()
        let relaunchedPicker = app.windows.firstMatch.buttons["ocr-language-picker"]
        XCTAssertTrue(relaunchedPicker.waitForExistence(timeout: 5))
        XCTAssertEqual(relaunchedPicker.value as? String, englishName)
    }

    func testAutoDetectWaitsForLanguagePackAndShowsDetectedLanguage() throws {
        guard #available(macOS 13.3, *) else {
            throw XCTSkip("Opening a PDF through XCUIApplication requires macOS 13.3")
        }
        let directory = try makeLanguagePackDirectory()
        let inventory = try runCommand("tesseract", "--list-langs")
        let inventoryHeader = inventory.output.split(whereSeparator: \.isNewline)
            .first { $0.hasPrefix("List of available languages") }
        let path = try XCTUnwrap(inventoryHeader?.split(separator: "\"").dropFirst().first)
        let installedData = URL(fileURLWithPath: String(path), isDirectory: true)
        let englishPack = installedData.appending(path: "eng.traineddata").resolvingSymlinksInPath()
        try XCTSkipUnless(FileManager.default.isReadableFile(atPath: englishPack.path), "An English Tesseract pack is required")
        let ocrmyPDF = try runCommand("ocrmypdf", "--version")
        try XCTSkipUnless(ocrmyPDF.status == 0, "OCRmyPDF is required to verify that the job resumes")

        // Use the installed OCR configuration files while controlling the available models.
        for name in ["configs", "tessconfigs"] {
            let configuration = installedData.appending(path: name)
            if FileManager.default.fileExists(atPath: configuration.path) {
                try FileManager.default.createSymbolicLink(
                    at: directory.appending(path: name), withDestinationURL: configuration
                )
            }
        }
        try Data().write(to: directory.appending(path: "output_test_only.traineddata"))
        let source = try makeEnglishPDF(in: directory)
        let destination = directory.appending(path: "Missing language pack ocr.pdf")

        let app = XCUIApplication()
        app.launchEnvironment["TESSDATA_PREFIX"] = directory.path
        try isolatePreferences(for: app)
        app.open(source)

        let dialog = app.staticTexts["ocr-language-pack-dialog"]
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        let englishName = app.staticTexts["ocr-language-pack-name-eng"]
        XCTAssertTrue(englishName.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["ocr-language-pack-guide"].firstMatch.exists)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))

        XCTAssertEqual(app.buttons.matching(identifier: "ocr-language-pack-recheck").count, 1)
        let checkAgain = app.buttons["ocr-language-pack-recheck"]
        checkAgain.click()
        XCTAssertTrue(app.staticTexts["ocr-language-pack-check-message"].waitForExistence(timeout: 5))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))

        try FileManager.default.copyItem(at: englishPack, to: directory.appending(path: "eng.traineddata"))
        checkAgain.click()
        let completed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: destination.path)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 25), .completed)

        let picker = app.windows.firstMatch.buttons["ocr-language-picker"]
        let pickerEnabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: picker)
        XCTAssertEqual(XCTWaiter.wait(for: [pickerEnabled], timeout: 5), .completed)
        let summary = try XCTUnwrap(picker.value as? String)
        picker.click()
        let autoDetect = app.buttons["ocr-language-auto"]
        XCTAssertTrue(autoDetect.waitForExistence(timeout: 5))
        XCTAssertEqual(autoDetect.label, summary)
        XCTAssertFalse(summary.isEmpty)
    }

    private func makeEnglishPDF(in directory: URL) throws -> URL {
        let source = directory.appending(path: "Missing language pack.pdf")
        var page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let pdf = try XCTUnwrap(CGContext(source as CFURL, mediaBox: &page, nil))
        pdf.beginPDFPage(nil)
        pdf.textPosition = CGPoint(x: 36, y: 720)
        let font = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let sample = NSAttributedString(
            string: "The children walked to the library and picked out several books to read in the garden.",
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        )
        CTLineDraw(CTLineCreateWithAttributedString(sample), pdf)
        pdf.endPDFPage()
        pdf.closePDF()
        return source
    }

    private func isolatePreferences(for app: XCUIApplication) throws {
        let suite = "GUI4OCRMyPDF.UITests.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        app.launchEnvironment["GUI4OCR_UI_TEST_PREFERENCES"] = suite
        addTeardownBlock { preferences.removePersistentDomain(forName: suite) }
    }

    private func makeLanguagePackDirectory() throws -> URL {
        let tesseract = try runCommand("tesseract", "--version")
        try XCTSkipUnless(tesseract.status == 0, "Tesseract is required to check installed packs")

        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }

    private func runCommand(_ command: String, _ argument: String) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [command, argument]
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = [environment["PATH"] ?? "", "/opt/homebrew/bin:/opt/local/bin:/usr/local/bin"]
            .joined(separator: ":")
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        pipe.fileHandleForWriting.closeFile()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self))
    }

    private func checkLanguagePicker(in window: XCUIElement, app: XCUIApplication) {
        let picker = window.buttons["ocr-language-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertFalse((picker.value as? String ?? "").isEmpty)
        picker.click()

        let search = app.textFields["ocr-language-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("por")
        XCTAssertTrue(app.checkBoxes["ocr-language-por"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ocr-language-refresh"].exists)
        app.buttons["ocr-language-done"].click()
        XCTAssertFalse(search.exists)
    }

    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}
