//
//  GUI4OCRMyPDFApp.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import SwiftUI
import UniformTypeIdentifiers

let appPreferences: UserDefaults = {
    #if DEBUG
    if let suite = ProcessInfo.processInfo.environment["GUI4OCR_UI_TEST_PREFERENCES"],
       !suite.isEmpty,
       let defaults = UserDefaults(suiteName: suite) {
        return defaults
    }
    #endif
    return .standard
}()

@main
struct GUI4OCRMyPDFApp: App {
    @NSApplicationDelegateAdaptor(OCRServiceProvider.self) private var serviceProvider
    
    @AppStorage("interfaceLanguage", store: appPreferences) private var interfaceLanguage = InterfaceLanguage.system
    
    var body: some Scene {
        WindowGroup(id: "main") {
            OCRMainWindow(serviceProvider: serviceProvider)
        }
        
        #if os(macOS)
        let localization = InterfaceLocalization(language: interfaceLanguage)
        Settings {
            SettingsView(ocrTask: serviceProvider.ocrTask)
                .environment(\.interfaceLocalization, localization)
                .environment(\.locale, localization.locale)
                .defaultAppStorage(appPreferences)
        }
        #endif
    }
    
}

struct OCRMainWindow: View {
    let serviceProvider: OCRServiceProvider
    var allowsWindowReopening = true
    @AppStorage("interfaceLanguage", store: appPreferences) private var interfaceLanguage = InterfaceLanguage.system
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let localization = InterfaceLocalization(language: interfaceLanguage)

        VStack {
            Header()
            ContentView(ocrTask: serviceProvider.ocrTask, interfaceLanguage: $interfaceLanguage)
        }
        .environment(\.interfaceLocalization, localization)
        .environment(\.locale, localization.locale)
        .background(MainWindowObserver(serviceProvider: serviceProvider).frame(width: 0, height: 0))
        .frame(minWidth: 410, idealWidth: 450, maxWidth: .infinity, minHeight: 550, idealHeight: 550, maxHeight: .infinity, alignment: .top)
        .onDrop(of: [UTType.pdf], delegate: serviceProvider.ocrTask)
        .onOpenURL { serviceProvider.ocrTask.runOcrTask(withPdfSource: $0) }
        .defaultAppStorage(appPreferences)
        .onAppear {
            if allowsWindowReopening {
                let openWindow = openWindow
                serviceProvider.openMainWindow = { openWindow(id: "main") }
            }
        }
    }
}

private struct MainWindowObserver: NSViewRepresentable {
    let serviceProvider: OCRServiceProvider

    func makeNSView(context: Context) -> WindowObserverView {
        let view = WindowObserverView()
        view.serviceProvider = serviceProvider
        return view
    }

    func updateNSView(_ view: WindowObserverView, context: Context) {}
}

private final class WindowObserverView: NSView {
    weak var serviceProvider: OCRServiceProvider?
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            serviceProvider?.mainWindowDidAppear(window)
        }
    }
}
