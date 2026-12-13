//
//  OCRLanguageDetection.swift
//  GUI4OCRMyPDF
//

import Foundation
import NaturalLanguage
import PDFKit
import Vision

enum OCRFailure: LocalizedError {
    case languageInventoryUnavailable
    case unreadablePDF
    case languageUndetermined
    case missingLanguagePacks([String])
    case commandFailed(Int32)
    case progressPluginUnavailable
    case updateInProgress

    var errorDescription: String? {
        let language = appPreferences.string(forKey: "interfaceLanguage") ?? InterfaceLanguage.system
        return description(localization: InterfaceLocalization(language: language))
    }

    func description(localization: InterfaceLocalization) -> String {
        switch self {
        case .languageInventoryUnavailable:
            localization.string("Could not check Tesseract language packs. Check that Tesseract is installed, then reopen the language picker.")
        case .unreadablePDF:
            localization.string("Auto-detect could not read this PDF. Check that the PDF opens, or choose the OCR languages manually.")
        case .languageUndetermined:
            localization.string("Auto-detect could not identify a language from the sampled pages. Choose the OCR languages and try again.")
        case .missingLanguagePacks(let codes):
            String(format: localization.string("Tesseract language packs are missing: %@. Install the packs or choose installed languages, then try again."), codes.joined(separator: ", "))
        case .commandFailed(let status):
            String(format: localization.string("OCRmyPDF exited with status %@. See Output for details."), String(status))
        case .progressPluginUnavailable:
            localization.string("The OCR progress plugin is missing from the application.")
        case .updateInProgress:
            localization.string("The app is updating. Try OCR again when the update finishes.")
        }
    }

    var canChooseLanguages: Bool {
        switch self {
        case .languageInventoryUnavailable, .unreadablePDF, .languageUndetermined:
            true
        case .missingLanguagePacks, .commandFailed, .progressPluginUnavailable, .updateInProgress:
            false
        }
    }
}

enum OCRLanguageDetection {
    static func validatePacks(_ languages: [String], installed: Set<String>) throws {
        let missing = languages.filter { !installed.contains($0) }
        guard missing.isEmpty else { throw OCRFailure.missingLanguagePacks(missing) }
    }

    static func detectLanguages(
        in pdfURL: URL,
        onProgress: @escaping @MainActor @Sendable (Int, Int) -> Void = { _, _ in }
    ) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            guard let document = PDFDocument(url: pdfURL), !document.isLocked, document.pageCount > 0 else {
                throw OCRFailure.unreadablePDF
            }

            let primary = samplePageIndices(pageCount: document.pageCount)
            let last = document.pageCount - 1
            let additional = [last / 4, 3 * last / 4].filter { !primary.contains($0) }
            for batch in [primary, additional] {
                var codes: [String] = []
                for index in batch {
                    await onProgress(index + 1, document.pageCount)
                    guard let page = document.page(at: index),
                          let text = try sampleText(on: page),
                          let code = detectLanguage(in: text) else { continue }
                    if !codes.contains(code) {
                        codes.append(code)
                    }
                }
                if !codes.isEmpty { return codes }
            }
            throw OCRFailure.languageUndetermined
        }.value
    }

    static func samplePageIndices(pageCount: Int) -> [Int] {
        guard pageCount > 3 else { return Array(0..<pageCount) }
        let last = pageCount - 1
        return [0, last / 2, last]
    }

    private static func sampleText(on page: PDFPage) throws -> String? {
        if let text = page.string, hasEnoughLetters(text) {
            return text
        }
        guard let pdfPage = page.pageRef, let image = render(pdfPage) else { return nil }

        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image)
        try handler.perform([request])
        let text = (request.results ?? [])
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
        return hasEnoughLetters(text) ? text : nil
    }

    private static func render(_ page: CGPDFPage) -> CGImage? {
        let bounds = page.getBoxRect(.cropBox)
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else {
            return nil
        }

        let rotated = page.rotationAngle % 180 != 0
        let longestSide = max(bounds.width, bounds.height)
        let width = max(1, Int(((rotated ? bounds.height : bounds.width) / longestSide * 1_200).rounded()))
        let height = max(1, Int(((rotated ? bounds.width : bounds.height) / longestSide * 1_200).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }

        let imageBounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(imageBounds)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: imageBounds, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    private static func hasEnoughLetters(_ text: String) -> Bool {
        text.unicodeScalars.lazy.filter(CharacterSet.letters.contains).prefix(50).count == 50
    }

    private static func detectLanguage(in text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let candidates = recognizer.languageHypotheses(withMaximum: 2).sorted { $0.value > $1.value }
        guard let best = candidates.first, best.key != .undetermined, best.value >= 0.85,
              best.value - (candidates.dropFirst().first?.value ?? 0) >= 0.20 else { return nil }

        switch best.key {
        case .simplifiedChinese: return "chi_sim"
        case .traditionalChinese: return "chi_tra"
        case .norwegian: return "nor"
        default: return Locale.Language(identifier: best.key.rawValue).languageCode?.identifier(.alpha3)
        }
    }
}
