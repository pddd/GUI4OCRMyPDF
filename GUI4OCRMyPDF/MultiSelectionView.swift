//
//  MultiSelectionView.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 22.12.22.
//

import SwiftUI

struct MultiSelectionView: View {
    let options: [String]
    let optionToString: (String) -> String

    @Binding var selected: [String]
    @Environment(\.interfaceLocalization) private var localization
    
    var body: some View {
        //        VStack {
        //            Spacer()
        //            HStack {
        //                List {
        //                    ForEach(options.sorted(by: >), id: \.key) { opt in
        //                        Button(action: { toggleSelection(key: opt.key) }) {
        //                            HStack {
        //                                Spacer()
        //                                Text(optionToString(opt.key))
        //
        //                                if selected.contains { $0 == opt.key } {
        //                                    Image(systemName: "checkmark").foregroundColor(.accentColor)
        //
        //                                }
        //                                Spacer()
        //                            }.scaledToFit()
        //                        }.buttonStyle(.link)
        //
        //                    }
        //                }.listStyle(.inset)
        //                    .scaledToFit()
        //
        //            }.scaledToFit()
        //            Spacer()
        //        }
        //GroupBox(label:Label("OCR Languages Options", systemImage: "globe").font(Font.headline)) {
        Text(verbatim: localization.string("PDF Text Languages")).font(.headline)
        Form {
            
            ForEach(options.sorted(by: >), id: \.self) { code in
                Toggle(optionToString(code), isOn: Binding(
                    get: { selected.contains(code) },
                    set: { toggleSelection(append: $0, key: code) }) )
                .toggleStyle(.switch)
            }
            
        }
        
        // }
        
    }
    
    //    private func toggleSelection(key: String) {
    //        if let existingIndex = selected.firstIndex(where: { $0 == key }) {
    //            selected.remove(at: existingIndex)
    //        } else {
    //            selected.append(key)
    //        }
    //    }
    
    private func toggleSelection(append: Bool, key: String) {
        if append {
            selected.append(key)
        } else {
            selected.removeAll(where: {$0 == key})
        }
    }
}

struct MultiSelectionView_Previews: PreviewProvider {
    
    @State static var selected = ["pol"]
    
    static var previews: some View {
        NavigationStack {
            MultiSelectionView(
                options: Array(OCRLanguageOptions.languageNames.keys),
                optionToString: { OCRLanguageOptions.languageNames[$0] ?? $0 },
                selected: $selected
            )
        }.frame(width: 400, height: 300, alignment: .center)
    }
}
