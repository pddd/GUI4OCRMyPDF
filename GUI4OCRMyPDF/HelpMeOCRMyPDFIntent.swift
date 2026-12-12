//
//  HelpMeOCRMyPDFIntent.swift
//  HelpMeOCRMyPDFIntent
//
//  Created by Przemyslaw Dul on 05.02.23.
//

import AppIntents

struct HelpMeOCRMyPDFIntent: AppIntent {
    static var title: LocalizedStringResource = "Help me ocr my PDF"
    
    static var description = IntentDescription("Runs OCR on your pdf")
    
    @Parameter(title: "Source PDF")
    var sourcePDF: URL
    
    func perform() async throws -> some IntentResult {
        try await OCRTask().runOcr(pdfSourceUrl: sourcePDF)
        return .result()
    }
}
