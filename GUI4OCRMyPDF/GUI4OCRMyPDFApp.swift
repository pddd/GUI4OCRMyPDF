//
//  GUI4OCRMyPDFApp.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import SwiftUI
import UniformTypeIdentifiers
import AppKit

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
        ocrTask.runOcrTasks(withPdfSources: sourceURLs)
    }
}

@main
struct GUI4OCRMyPDFApp: App {
    @NSApplicationDelegateAdaptor(OCRServiceProvider.self) private var serviceProvider
    @AppStorage("interfaceLanguage") private var interfaceLanguage = InterfaceLanguage.system
    
    var body: some Scene {
        let localization = InterfaceLocalization(language: interfaceLanguage)

        WindowGroup {
            VStack() {
                Header()
                ContentView(ocrTask: serviceProvider.ocrTask, interfaceLanguage: $interfaceLanguage)
            }
            .environment(\.interfaceLocalization, localization)
            .environment(\.locale, localization.locale)
            .frame(minWidth: 410, idealWidth: 450, maxWidth: .infinity, minHeight: 550, idealHeight: 550, maxHeight: .infinity, alignment: .top)
            .onDrop(of: [UTType.pdf], delegate: serviceProvider.ocrTask)
            .onOpenURL(perform: {dropedPdf in serviceProvider.ocrTask.runOcrTask(withPdfSource: dropedPdf)})
        }
        
#if os(macOS)
        Settings {
            SettingsView()
                .environment(\.interfaceLocalization, localization)
                .environment(\.locale, localization.locale)
        }
#endif
    }
}

