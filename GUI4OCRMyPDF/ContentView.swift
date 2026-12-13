//
//  ContentView.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 14.12.22.
//

import SwiftUI
import Foundation
import Combine

struct ContentView: View {
    
    @ObservedObject var ocrTask: OCRTask
    @Binding var interfaceLanguage: String
    @Environment(\.interfaceLocalization) private var localization
    @State private var expandedResult = false
    @State private var showLanguagePicker = false
    @State private var alertFailure: Error?
    @State private var presentedLanguagePackPrompt: OCRLanguagePackPrompt?
    @Environment(\.controlActiveState) private var windowActivity
    
    
    private let settingsIcon = "gearshape.fill"
    
    var body: some View {
        
        VStack(alignment: .center) {
            OCRButton(ocrTask: ocrTask)
            
            GroupBox(label:
                        Label(localization.string("OCR Settings"), systemImage: settingsIcon)
            ) {
                GeneralSettingsView(
                    showLanguagePicker: $showLanguagePicker,
                    languageOptions: $ocrTask.languageOptions,
                    detectedLanguages: ocrTask.detectedLanguages
                )
            }.disabled(ocrTask.lockedSettings)
            
            DisclosureGroup(localization.string("Output"), isExpanded: $expandedResult) {
                ScrollViewReader { scrollView in
                    ScrollView {
                        Text(ocrTask.output).id("Result Text")
                            .accessibilityIdentifier("ocr-task-output")
                            .onReceive(ocrTask.$output) { output in
                                //taskOutput = output
                                withAnimation{
                                    scrollView.scrollTo("Result Text",anchor: UnitPoint.bottom)
                                }
                            }
                    }
                }.frame(minHeight: 50.0, maxHeight: 100.0)
                if (ocrTask.processedPdfs.count>0 && !ocrTask.isRunning) {
                    HStackLayout {
                        Button(action: {
                            NSWorkspace.shared.open(ocrTask.processedPdfs[0])
                        }, label: {
                            Text(verbatim: localization.string("Open PDF"))
                        })
                        Button(action: {
                            NSWorkspace.shared.activateFileViewerSelecting([ocrTask.processedPdfs[0]])
                        }, label: {
                            Text(verbatim: localization.string("Show in Finder"))
                        })
                    }.id("Result File Buttons")
                }
            }

            Spacer(minLength: 12)

            Picker(localization.string("Interface Language"), selection: Binding(
                get: {
                    interfaceLanguage == InterfaceLanguage.system || InterfaceLanguage.available().contains(interfaceLanguage)
                        ? interfaceLanguage : InterfaceLanguage.english
                },
                set: { interfaceLanguage = $0 }
            )) {
                Text(verbatim: localization.string("System Default")).tag(InterfaceLanguage.system)
                ForEach(InterfaceLanguage.available(), id: \.self) { language in
                    Text(verbatim: InterfaceLanguage.menuTitle(for: language)).tag(language)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("interface-language")
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .onReceive(ocrTask.$failure) { failure in
            if case .missingLanguagePacks = failure as? OCRFailure {
                expandedResult = true
                alertFailure = nil
            } else {
                alertFailure = failure
            }
        }
        .alert(localization.string("OCR could not run"), isPresented: Binding(
            get: { alertFailure != nil },
            set: { if !$0 { ocrTask.failure = nil } }
        ), presenting: alertFailure) { error in
            if (error as? OCRFailure)?.canChooseLanguages == true {
                Button(localization.string("Choose Languages")) { showLanguagePicker = true }
            }
            Button(localization.string("OK"), role: .cancel) {}
        } message: { error in
            Text(verbatim: (error as? OCRFailure)?.description(localization: localization) ?? error.localizedDescription)
        }
        .onReceive(ocrTask.$languagePackPrompt.receive(on: DispatchQueue.main)) { prompt in
            guard let prompt else {
                presentedLanguagePackPrompt = nil
                return
            }
            if windowActivity == .key {
                presentLanguagePackPrompt(prompt)
            } else {
                // Let the key window claim the prompt before using another open window.
                DispatchQueue.main.async { presentLanguagePackPrompt(prompt) }
            }
        }
        .sheet(item: $presentedLanguagePackPrompt) { prompt in
            InstallLanguagePacksView(ocrTask: ocrTask)
                .onDisappear { ocrTask.cancelLanguagePackPrompt(id: prompt.id) }
        }
        .padding()
        .frame(alignment: .top)
    }

    private func presentLanguagePackPrompt(_ prompt: OCRLanguagePackPrompt) {
        if ocrTask.claimLanguagePackPrompt(id: prompt.id) {
            presentedLanguagePackPrompt = prompt
        }
    }
}

private struct InstallLanguagePacksView: View {
    @ObservedObject var ocrTask: OCRTask
    @Environment(\.interfaceLocalization) private var localization

    var body: some View {
        if let prompt = ocrTask.languagePackPrompt {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: localization.string("Install Tesseract language packs"))
                    .font(.headline)
                    .accessibilityIdentifier("ocr-language-pack-dialog")
                Text(verbatim: localization.string("Auto-detect found languages that need additional Tesseract packs. Install them, then check again to continue OCR."))
                    .fixedSize(horizontal: false, vertical: true)
                if let checkMessage = prompt.checkMessage {
                    Text(checkMessage)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ocr-language-pack-check-message")
                }
                ForEach(prompt.missing, id: \.self) { code in
                    HStack {
                        Text(verbatim: OCRLanguageCatalog.name(for: code, locale: localization.locale))
                            .accessibilityIdentifier("ocr-language-pack-name-\(code)")
                        Text(code)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                Link(localization.string("Install language packs"), destination: OCRLanguageCatalog.installationGuide)
                    .accessibilityIdentifier("ocr-language-pack-guide")

                HStack {
                    if prompt.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Spacer()
                    Button(localization.string("Cancel"), role: .cancel) { ocrTask.cancelLanguagePackPrompt(id: prompt.id) }
                        .keyboardShortcut(.cancelAction)
                    Button(localization.string("Check Again")) { Task { await ocrTask.recheckLanguagePacks(id: prompt.id) } }
                        .keyboardShortcut(.defaultAction)
                        .disabled(prompt.isChecking)
                        .accessibilityIdentifier("ocr-language-pack-recheck")
                }
            }
            .padding(20)
            .frame(width: 410)
        }
    }
}


struct ContentView_Previews: PreviewProvider {
    @StateObject static var ocrTask = OCRTask()
    
    static var previews: some View {
        
        VStack() {
            Header()
            ContentView(ocrTask: ocrTask, interfaceLanguage: .constant(InterfaceLanguage.system))
        }.frame(minWidth: 400, idealWidth: 400, maxWidth: .infinity, minHeight: 330, idealHeight: 330, maxHeight: .infinity, alignment: .top)
            .environment(\.sizeCategory, .medium)
            .previewInterfaceOrientation(.landscapeLeft)
            .previewLayout(.fixed(width: /*@START_MENU_TOKEN@*/400.0/*@END_MENU_TOKEN@*/, height: 460))
            .previewDisplayName("App")
        
        
    }
}
