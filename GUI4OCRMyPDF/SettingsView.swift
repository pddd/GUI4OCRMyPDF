//
//  SettingsView.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 03.01.23.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.interfaceLocalization) private var localization
    private let settingsIcon = "gearshape.fill"
    
    private enum Tabs: Hashable {
        case general, advanced
    }
    var body: some View {
        TabView {
            GeneralSettingsView()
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
        .padding(20)
        .frame(minWidth: 375, minHeight: 250)
    }
}

struct GeneralSettingsView: View {
    @Environment(\.interfaceLocalization) private var localization
    
    @AppStorage("outputPDFA") var outputPDFA = true
    @AppStorage("inPlace") var inPlace = false
    @AppStorage("correctPageRotation") var correctPageRotation = true
    @AppStorage("redoOCR") var redoOCR = true
    @AppStorage("OCRLanguageOptions") var oOCRLanguageOptions = OCRLanguageOptions()
    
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
                    label: localization.string("PDF Text Languages"),
                    options: Array(OCRLanguageOptions.languageNames.keys),
                    optionToString: { code in
                        OCRLanguageOptions.languageNames[code].map(localization.string) ?? code
                    },
                    selected: $oOCRLanguageOptions.selected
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
        oOCRLanguageOptions.selected = ["eng", "deu"]
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}
