//
//  OCRTask.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 01.01.23.
//

import SwiftUI
import DequeModule
import OSLog
import UniformTypeIdentifiers

struct OCRLanguagePackPrompt: Identifiable {
    let id = UUID()
    let required: [String]
    var missing: [String]
    var isChecking = false
    var checkMessage: String?
}

struct OCRProgress {
    let event: Shell.ProgressEvent
    let started: Date
    let stageStarted: Date
}

@MainActor
class OCRTask: ObservableObject, DropDelegate {
    enum Stage: Equatable {
        case preparingPDF
        case detectingLanguages
        case checkingLanguagePacks
        case waitingForLanguagePacks
        case runningOCR

        var title: String {
            switch self {
            case .preparingPDF: "Preparing PDF…"
            case .detectingLanguages: "Detecting document languages…"
            case .checkingLanguagePacks: "Checking language packs…"
            case .waitingForLanguagePacks: "Waiting for language packs…"
            case .runningOCR: "Running OCR…"
            }
        }
    }

    let testMode: Bool

    @Published var isRunning = false {
        didSet { if isRunning { failure = nil } }
    }
    @Published private(set) var stage = Stage.preparingPDF
    @Published var lockedSettings = false
    @Published private(set) var isUpdatingApp = false
    @Published var output = ""
    @Published var failure: Error?
    @Published var languageOptions = OCRLanguageOptions() {
        didSet {
            preferences.set(languageOptions.selected, forKey: "OCRLanguageSelection")
            preferences.set(languageOptions.fallback, forKey: "OCRLanguageFallback")
        }
    }
    @Published private(set) var detectedLanguages: [String] = []
    @Published private(set) var detectionPage: (page: Int, total: Int)?
    @Published private(set) var ocrProgress: OCRProgress?
    @Published private(set) var languagePackPrompt: OCRLanguagePackPrompt?
    private var languagePackWaiter: CheckedContinuation<Void, Error>?
    private var languagePackPromptClaimed = false
    private let preferences: UserDefaults
    private var localization: InterfaceLocalization {
        InterfaceLocalization(language: preferences.string(forKey: "interfaceLanguage") ?? InterfaceLanguage.system)
    }

    @AppStorage("outputPDFA") var outputPDFA = true
    @AppStorage("inPlace") var inPlace = false
    @AppStorage("correctPageRotation") var correctPageRotation = true
    @AppStorage("redoOCR") var redoOCR = true

    init(activateTestMode: Bool = false, preferences: UserDefaults = appPreferences) {
        self.testMode = activateTestMode
        self.preferences = preferences
        let selected: [String]
        if let saved = preferences.stringArray(forKey: "OCRLanguageSelection") {
            selected = saved
        } else if let legacy = preferences.string(forKey: "OCRLanguageOptions") {
            do {
                selected = try JSONDecoder().decode([String].self, from: Data(legacy.utf8))
            } catch {
                Logger().error("Could not restore OCR language selection: \(error.localizedDescription, privacy: .public)")
                selected = []
            }
        } else {
            selected = []
        }
        languageOptions = OCRLanguageOptions(
            selected: selected, fallback: preferences.stringArray(forKey: "OCRLanguageFallback") ?? []
        )
        _outputPDFA = AppStorage(wrappedValue: true, "outputPDFA", store: preferences)
        _inPlace = AppStorage(wrappedValue: false, "inPlace", store: preferences)
        _correctPageRotation = AppStorage(wrappedValue: true, "correctPageRotation", store: preferences)
        _redoOCR = AppStorage(wrappedValue: true, "redoOCR", store: preferences)
    }

    var processedPdfs: Deque<URL> = []

    func beginAppUpdate() -> Bool {
        guard !lockedSettings, !isRunning, !isUpdatingApp else { return false }
        isUpdatingApp = true
        return true
    }

    func endAppUpdate() {
        isUpdatingApp = false
    }

    func selectFileAndRunOcrTask() {
        guard !lockedSettings, !isUpdatingApp else { return }
        lockedSettings = true
        let source = testMode ? nil : selectPDF()
        runOcrTask(withPdfSource: source)
    }

    func runOcrTask(withPdfSource source: URL?, stagedDirectory: URL? = nil) {
        guard !isUpdatingApp else {
            if let stagedDirectory { try? FileManager.default.removeItem(at: stagedDirectory) }
            output = OCRFailure.updateInProgress.description(localization: localization)
            return
        }
        guard !isRunning, source != nil || testMode else {
            if !isRunning { lockedSettings = false }
            if let stagedDirectory { try? FileManager.default.removeItem(at: stagedDirectory) }
            return
        }

        output = ""
        withAnimation {
            stage = .preparingPDF
            lockedSettings = true
            isRunning = true
        }
        Task {
            defer {
                withAnimation {
                    isRunning = false
                    lockedSettings = false
                }
            }

            do {
                if testMode {
                    stage = .runningOCR
                    try await Task.sleep(for: .seconds(3))
                } else if let source {
                    let destination = try await runOcr(pdfSourceUrl: source, canPromptForLanguagePacks: true)
                    if stagedDirectory != nil, destination != source {
                        try? FileManager.default.removeItem(at: source)
                    }
                }
            } catch {
                if let stagedDirectory { try? FileManager.default.removeItem(at: stagedDirectory) }
                guard !(error is CancellationError) else { return }
                output += "\n" + ((error as? OCRFailure)?.description(localization: localization) ?? error.localizedDescription) + "\n"
                failure = error
            }
        }
    }

    func runOcr(pdfSourceUrl source: URL?) async {
        guard let source else { return }
        do {
            try await runOcr(pdfSourceUrl: source, canPromptForLanguagePacks: false)
        } catch {
            let message = (error as? OCRFailure)?.description(localization: localization) ?? error.localizedDescription
            output += "\n" + message + "\n"
            if failure == nil { failure = error }
        }
    }

    @discardableResult
    func runOcr(pdfSourceUrl source: URL, canPromptForLanguagePacks: Bool = false) async throws -> URL {
        guard !isUpdatingApp else { throw OCRFailure.updateInProgress }
        let hasScope = source.startAccessingSecurityScopedResource()
        defer { if hasScope { source.stopAccessingSecurityScopedResource() } }

        let options = languageOptions
        let destination = targetUrl(sourceUrl: source, inPlace: inPlace)
        let arguments = optionsToShellArgs(source: source, destination: destination)
        detectedLanguages = []
        detectionPage = nil
        ocrProgress = nil

        let languages: [String]
        if options.selected.isEmpty {
            stage = .detectingLanguages
            do {
                languages = try await OCRLanguageDetection.detectLanguages(in: source) { [weak self] page, total in
                    self?.detectionPage = (page, total)
                }
                detectedLanguages = languages
            } catch OCRFailure.languageUndetermined where !options.fallback.isEmpty {
                languages = options.fallback
                let names = OCRLanguageCatalog.formattedNames(for: languages, locale: localization.locale)
                output += String(format: localization.string("Auto-detect could not identify the document language. Using %@."), names) + "\n"
            }
        } else {
            languages = options.selected
        }

        stage = .checkingLanguagePacks
        let installed = try await Shell.installedLanguages()
        do {
            try OCRLanguageDetection.validatePacks(languages, installed: installed)
        } catch OCRFailure.missingLanguagePacks(let missing) where !detectedLanguages.isEmpty && canPromptForLanguagePacks {
            stage = .waitingForLanguagePacks
            try await withCheckedThrowingContinuation { continuation in
                languagePackWaiter = continuation
                languagePackPrompt = OCRLanguagePackPrompt(required: languages, missing: missing)
            }
        }

        stage = .runningOCR
        let codes = languages.joined(separator: "+")
        output += String(format: localization.string("OCR languages: %@"), codes) + "\n"
        let started = Date()
        try await Shell.executeOCR(ocrArgs: ["-l", codes] + arguments, progress: { event in
            let now = Date()
            let old = self.ocrProgress
            let stageStarted = event.kind == "start" || old?.event.stage != event.stage
                ? now : (old?.stageStarted ?? now)
            self.ocrProgress = OCRProgress(event: event, started: started, stageStarted: stageStarted)
        }) { output += $0 }
        processedPdfs.prepend(destination)
        if processedPdfs.count > 10 { processedPdfs.removeLast() }
        return destination
    }

    func recheckLanguagePacks(id: UUID) async {
        guard var prompt = languagePackPrompt, prompt.id == id, !prompt.isChecking else { return }
        prompt.isChecking = true
        prompt.checkMessage = nil
        languagePackPrompt = prompt

        do {
            let installed = try await Shell.installedLanguages()
            try OCRLanguageDetection.validatePacks(prompt.required, installed: installed)
            finishLanguagePackPrompt(id: prompt.id, result: .success(()))
        } catch {
            guard languagePackPrompt?.id == prompt.id else { return }
            prompt.isChecking = false
            if case OCRFailure.missingLanguagePacks(let missing) = error {
                prompt.missing = missing
                prompt.checkMessage = localization.string("The packs listed below are still missing.")
            } else {
                prompt.checkMessage = (error as? OCRFailure)?.description(localization: localization) ?? error.localizedDescription
            }
            languagePackPrompt = prompt
        }
    }

    func claimLanguagePackPrompt(id: UUID) -> Bool {
        guard languagePackPrompt?.id == id, !languagePackPromptClaimed else { return false }
        languagePackPromptClaimed = true
        return true
    }

    func cancelLanguagePackPrompt(id: UUID) {
        finishLanguagePackPrompt(id: id, result: .failure(CancellationError()))
    }

    private func finishLanguagePackPrompt(id: UUID, result: Result<Void, Error>) {
        guard languagePackPrompt?.id == id else { return }
        let waiter = languagePackWaiter
        languagePackWaiter = nil
        languagePackPromptClaimed = false
        languagePackPrompt = nil
        waiter?.resume(with: result)
    }

    private func optionsToShellArgs(source: URL, destination: URL) -> [String] {
        var args: [String] = []
        if redoOCR { args.append("--redo-ocr") }
        if !outputPDFA { args += ["--output-type", "pdf"] }
        if !correctPageRotation { args.append("--rotate-pages") }
        args += [source.path(percentEncoded: false), destination.path(percentEncoded: false)]
        return args
    }

    private func targetUrl(sourceUrl: URL, inPlace: Bool) -> URL {
        if inPlace { return sourceUrl }
        let sourceName = sourceUrl.deletingPathExtension().lastPathComponent
        return sourceUrl.deletingLastPathComponent().appending(path: sourceName + " ocr")
            .appendingPathExtension(sourceUrl.pathExtension)
    }

    private func selectPDF() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.urls.first : nil
    }

    func performDrop(info: DropInfo) -> Bool {
        guard !lockedSettings, !isUpdatingApp,
              let provider = info.itemProviders(for: [.pdf]).first else { return false }

        _ = provider.loadFileRepresentation(for: .pdf, openInPlace: true) { [self] url, isInPlace, error in
            do {
                if let error { throw error }
                guard let url else { throw CocoaError(.fileReadUnknown) }
                if isInPlace {
                    Task { @MainActor in runOcrTask(withPdfSource: url) }
                } else {
                    // The provider may remove its copy when this callback returns.
                    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                    let staged = directory.appending(path: url.lastPathComponent)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                    do {
                        try FileManager.default.copyItem(at: url, to: staged)
                    } catch {
                        try? FileManager.default.removeItem(at: directory)
                        throw error
                    }
                    Task { @MainActor in runOcrTask(withPdfSource: staged, stagedDirectory: directory) }
                }
            } catch {
                Task { @MainActor in failure = error }
            }
        }
        return true
    }
}
