//
//  GUI4OCRMyPDFApp.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import SwiftUI
import UniformTypeIdentifiers

@main
struct GUI4OCRMyPDFApp: App {
    private static let preferences: UserDefaults = {
        #if DEBUG
        if let suite = ProcessInfo.processInfo.environment["GUI4OCR_UI_TEST_PREFERENCES"],
           let preferences = UserDefaults(suiteName: suite) {
            return preferences
        }
        #endif
        return .standard
    }()

    @AppStorage("interfaceLanguage", store: GUI4OCRMyPDFApp.preferences)
    private var interfaceLanguage = InterfaceLanguage.system
    @StateObject private var ocrTask = OCRTask(preferences: GUI4OCRMyPDFApp.preferences)
    
    var body: some Scene {
        let localization = InterfaceLocalization(language: interfaceLanguage)

        WindowGroup {
            VStack() {
                Header()
                ContentView(ocrTask: ocrTask, interfaceLanguage: $interfaceLanguage)
            }
            .environment(\.interfaceLocalization, localization)
            .environment(\.locale, localization.locale)
            .frame(minWidth: 410, idealWidth: 450, maxWidth: .infinity, minHeight: 550, idealHeight: 550, maxHeight: .infinity, alignment: .top)
            .onDrop(of: [UTType.pdf], delegate: ocrTask)
            .onOpenURL(perform: {dropedPdf in ocrTask.runOcrTask(withPdfSource: dropedPdf)})
            .defaultAppStorage(Self.preferences)
        }
        
#if os(macOS)
        Settings {
            SettingsView(ocrTask: ocrTask)
                .environment(\.interfaceLocalization, localization)
                .environment(\.locale, localization.locale)
                .defaultAppStorage(Self.preferences)
        }
#endif
    }
}

