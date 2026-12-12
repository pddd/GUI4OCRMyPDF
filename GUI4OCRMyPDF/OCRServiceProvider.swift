import AppKit
import SwiftUI

@MainActor
final class OCRServiceProvider: NSObject, NSApplicationDelegate {
    let ocrTask = OCRTask()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.servicesProvider = self
    }

    static func selectedPDFURLs(from pasteboard: NSPasteboard) -> [URL]? {
        guard let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !urls.isEmpty else {
            return nil
        }

        guard urls.allSatisfy({ $0.pathExtension.caseInsensitiveCompare("pdf") == .orderedSame }) else {
            return nil
        }
        return urls
    }

    @objc func ocrPDF(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>?) {
        guard let sourceURLs = Self.selectedPDFURLs(from: pasteboard) else {
            error?.pointee = "Select one or more PDF files." as NSString
            return
        }

        guard !ocrTask.lockedSettings else {
            error?.pointee = "OCR is already running. Try again when it finishes." as NSString
            return
        }
        ocrTask.output = ""
        withAnimation {
            ocrTask.lockedSettings = true
            ocrTask.isRunning = true
        }
        Task { await processPDFs(sourceURLs) }
    }

    private func processPDFs(_ sources: [URL]) async {
        defer {
            withAnimation {
                ocrTask.isRunning = false
                ocrTask.lockedSettings = false
            }
        }

        for source in sources {
            if sources.count > 1 { ocrTask.output += "\n\(source.lastPathComponent)\n" }
            await ocrTask.runOcr(pdfSourceUrl: Optional(source))
        }
    }
}
