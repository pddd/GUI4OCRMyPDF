import AppKit
import SwiftUI

@MainActor
final class OCRServiceProvider: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let ocrTask = OCRTask()
    lazy var updates = AppUpdateCoordinator(ocrTask: ocrTask, preferences: appPreferences)
    var openMainWindow: (() -> Void)?
    private weak var mainWindow: NSWindow?
    private var serviceWindow: NSWindow?
    private var needsWindowPresentation = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.servicesProvider = self
        updates.start()
    }

    func mainWindowDidAppear(_ window: NSWindow) {
        mainWindow = window
        if needsWindowPresentation {
            showMainWindow(window)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === serviceWindow {
            serviceWindow = nil
        }
    }

    private func presentMainWindow() {
        let application = NSApplication.shared
        application.unhide(nil)
        if let window = mainWindow, window.isVisible || window.isMiniaturized {
            showMainWindow(window)
        } else if let window = serviceWindow {
            showMainWindow(window)
        } else if let openMainWindow {
            needsWindowPresentation = true
            openMainWindow()
            application.activate(ignoringOtherApps: true)
        } else {
            let controller = NSHostingController(rootView: OCRMainWindow(serviceProvider: self, allowsWindowReopening: false))
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "GUI4OCRMyPDF"
            window.setContentSize(NSSize(width: 450, height: 550))
            window.center()
            serviceWindow = window
            mainWindow = window
            showMainWindow(window)
        }
    }

    private func showMainWindow(_ window: NSWindow) {
        needsWindowPresentation = false
        NSApplication.shared.unhide(nil)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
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

        guard !ocrTask.isUpdatingApp else {
            error?.pointee = OCRFailure.updateInProgress.localizedDescription as NSString
            return
        }
        presentMainWindow()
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
