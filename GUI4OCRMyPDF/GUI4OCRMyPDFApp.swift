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
        let localization = InterfaceLocalization(language: interfaceLanguage)

        WindowGroup(id: "main") {
            OCRMainWindow(serviceProvider: serviceProvider)
        }
        .commands {
            UpdateHelpCommands(updates: serviceProvider.updates, localization: localization)
            AboutCommand(localization: localization)
        }
        
        #if os(macOS)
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

private struct AboutCommand: Commands {
    let localization: InterfaceLocalization

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                let credits = NSAttributedString(
                    string: "GitHub",
                    attributes: [
                        .link: URL(string: "https://github.com/pddd/GUI4OCRMyPDF")!,
                        .paragraphStyle: style,
                        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
                    ]
                )
                NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
            } label: {
                let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? "GUI4OCRMyPDF"
                Text(verbatim: String(format: localization.string("About %@"), name))
            }
        }
    }
}

private struct UpdateHelpCommands: Commands {
    @ObservedObject var updates: AppUpdateCoordinator
    let localization: InterfaceLocalization

    var body: some Commands {
        CommandGroup(after: .help) {
            Toggle(isOn: $updates.automaticallyChecksForUpdates) {
                Text(verbatim: localization.string("Automatically Check for Updates"))
            }

            Button(action: updates.requestCheck) {
                Text(verbatim: updates.checkTitle(localization: localization))
            }
            .disabled(!updates.canRequestCheck)
        }
    }
}
