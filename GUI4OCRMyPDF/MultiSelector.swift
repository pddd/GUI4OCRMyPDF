//
//  MultiSelector.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 22.12.22.
//

import SwiftUI

struct MultiSelector: View {
    let label: String
    let options: [String]
    let optionToString: (String) -> String

    @Binding var selected: [String]
    @Environment(\.interfaceLocalization) private var localization
    @Environment(\.locale) private var locale

    private var selectionSummary: String {
        guard !selected.isEmpty else { return localization.string("Choose Languages…") }

        let names = selected.map(optionToString)
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }
    
    @State private var showLanguageSheet = false
    var body: some View {
        let summary = selectionSummary

        LabeledContent(label) {
            Button(action: { showLanguageSheet = true }) {
                Text(verbatim: summary)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.leading)
                    .allowsTightening(true)
                    .truncationMode(Text.TruncationMode.tail)
                    .frame(maxWidth: 150)
                    .padding(2)
            }
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: summary))
            .accessibilityIdentifier("pdf-text-languages")
            .sheet(isPresented: $showLanguageSheet) {
                VStack (alignment: .center){
                    MultiSelectionView(options: options, optionToString: optionToString, selected: $selected)
                        .padding()
                    Button(localization.string("Done"), action: { showLanguageSheet = false })
                    .padding()
                }.frame(alignment: .center)
            }
            .buttonStyle(FancyButtonStyle())
        }
    }
}

struct FancyButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) var isEnabled
    private let backgroundColor = Color(NSColor.controlColor)
    private let foregroudColor = Color(NSColor.controlTextColor)
    func makeBody(configuration: Self.Configuration) -> some View {
        configuration.label
            .foregroundColor(foregroudColor)
            .opacity(configuration.isPressed || !isEnabled ? 0.3 : 1.0)
            .background(configuration.isPressed || !isEnabled ? backgroundColor.opacity(0.5) : backgroundColor)
            .cornerRadius(5)
            .shadow(color: Color.gray, radius: 10, x: 0, y: 0)
            .scaleEffect(configuration.isPressed ? 1.05 : 1.0)
    }
}

struct MultiSelector_Previews: PreviewProvider {
    
    @State static var selected = ["eng","pol","deu","nld"]
    
    static var previews: some View {
        
        MultiSelector(
            label: "PDF Text Languages",
            options: Array(OCRLanguageOptions.languageNames.keys),
            optionToString: { OCRLanguageOptions.languageNames[$0] ?? $0 },
            selected: $selected
        )
        
    }
}
