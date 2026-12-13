//
//  MultiSelector.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 22.12.22.
//

import SwiftUI

struct MultiSelector: View {
    @Environment(\.interfaceLocalization) private var localization
    @Binding var options: OCRLanguageOptions
    @Binding var isPresented: Bool
    let detectedLanguages: [String]

    var body: some View {
        let summary = options.summary(detectedLanguages: detectedLanguages, localization: localization)
        LabeledContent(localization.string("PDF Text Languages")) {
            Button {
                isPresented.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: summary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(Text(verbatim: localization.string("PDF Text Languages")))
            .accessibilityValue(Text(verbatim: summary))
            .help(summary)
            .accessibilityIdentifier("ocr-language-picker")
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                MultiSelectionView(selected: $options.selected, detectedLanguages: detectedLanguages) {
                    isPresented = false
                }
            }
        }
    }
}
