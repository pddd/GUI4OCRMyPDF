//
//  SettingsView.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 03.01.23.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.interfaceLocalization) private var localization
    @ObservedObject var ocrTask: OCRTask
    private let settingsIcon = "gearshape.fill"
    @State private var showLanguagePicker = false
    
    private enum Tabs: Hashable {
        case general, advanced
    }
    var body: some View {
        TabView {
            GeneralSettingsView(
                showLanguagePicker: $showLanguagePicker,
                languageOptions: $ocrTask.languageOptions,
                detectedLanguages: ocrTask.detectedLanguages
            )
                .tabItem {
                    Label(localization.string("OCR Settings"), systemImage: settingsIcon)
                }
                .tag(Tabs.general)
            //                AdvancedSettingsView()
            //                    .tabItem {
            //                        Label("Advanced", systemImage: "star")
            //                    }
            //                    .tag(Tabs.advanced)
        }
        .accessibilityIdentifier("ocr-settings-panel")
        .padding(20)
        .frame(minWidth: 375, minHeight: 250)
    }
}

struct GeneralSettingsView: View {
    @Environment(\.interfaceLocalization) private var localization
    @Binding var showLanguagePicker: Bool
    @Binding var languageOptions: OCRLanguageOptions
    let detectedLanguages: [String]
    
    @AppStorage("outputPDFA") var outputPDFA = true
    @AppStorage("inPlace") var inPlace = false
    @AppStorage("correctPageRotation") var correctPageRotation = true
    @AppStorage("redoOCR") var redoOCR = true
    
    var body: some View {
        VStack{
            Form() {
                
                Toggle(localization.string("Output PDF/A:"), isOn: $outputPDFA)
                    .toggleStyle(.switch)
                Toggle(localization.string("In Place:"), isOn: $inPlace)
                    .toggleStyle(.switch)
                Toggle(localization.string("Correct Page Rotation:"), isOn: $correctPageRotation)
                    .toggleStyle(.switch)
                Toggle(localization.string("Redo OCR:"), isOn: $redoOCR)
                    .toggleStyle(.switch)
                
                MultiSelector(
                    options: $languageOptions,
                    isPresented: $showLanguagePicker,
                    detectedLanguages: detectedLanguages
                )
            }
            HStack () {
                Button(action: resetSettings) {
                    Label(localization.string("Reset OCR Settings"), systemImage: "gearshape.arrow.triangle.2.circlepath")
                        .font(Font.footnote)
                }.buttonStyle(.link)
                
                Spacer()
            }
        }
        
    }
    
    func resetSettings() {
        outputPDFA = true
        inPlace = false
        correctPageRotation = true
        redoOCR = true
        languageOptions = OCRLanguageOptions()
    }
}

struct SettingsView_Previews: PreviewProvider {
    @StateObject static var ocrTask = OCRTask()

    static var previews: some View {
        SettingsView(ocrTask: ocrTask)
    }
}
