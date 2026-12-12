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
    @State private var taskOutput = ""
    @State private var expandedResult = false
    
    
    private let settingsIcon = "gearshape.fill"
    
    var body: some View {
        
        VStack(alignment: .center) {
            OCRButton(ocrTask: ocrTask)
            
            GroupBox(label:
                        Label(localization.string("OCR Settings"), systemImage: settingsIcon)
            ) {
                GeneralSettingsView()
            }.disabled(ocrTask.lockedSettings)
            
            DisclosureGroup(localization.string("Output"), isExpanded: $expandedResult) {
                ScrollViewReader { scrollView in
                    ScrollView {
                        Text(ocrTask.output).id("Result Text")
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
        .padding()
        .frame(alignment: .top)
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
