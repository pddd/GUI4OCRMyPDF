//
//  ProcessShellCommand.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 18.12.22.
//  This will only work, if we disable sandbox

import Foundation

enum Shell {
    private static let defaultPath = "/opt/local/bin:/opt/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/X11/bin:/opt/homebrew/bin"

    struct ProgressEvent: Decodable {
        let kind: String
        let stage: String
        let unit: String
        let current: Double
        let total: Double?

        var fraction: Double? {
            guard let total, total.isFinite, total > 0, current.isFinite else { return nil }
            return min(1, max(0, current / total))
        }

        static func parse(_ line: String) -> ProgressEvent? {
            let prefix = "@@GUI4OCR "
            guard line.hasPrefix(prefix),
                  let data = String(line.dropFirst(prefix.count)).data(using: .utf8),
                  let event = try? JSONDecoder().decode(ProgressEvent.self, from: data),
                  ["start", "update", "end"].contains(event.kind) else { return nil }
            return event
        }
    }

    static func installedLanguages() async throws -> Set<String> {
        do {
            return try await Task.detached(priority: .userInitiated) {
                var output = Data()
                try run("exec tesseract --list-langs") { output.append($0) }
                return try parseInstalledLanguages(String(decoding: output, as: UTF8.self))
            }.value
        } catch {
            throw OCRFailure.languageInventoryUnavailable
        }
    }

    static func parseInstalledLanguages(_ output: String) throws -> Set<String> {
        let lines = output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard !lines.contains(where: { $0.hasPrefix("Error") }),
              let headerIndex = lines.firstIndex(where: { $0.hasPrefix("List of available languages") }),
              let countStart = lines[headerIndex].lastIndex(of: "("),
              lines[headerIndex].hasSuffix("):"),
              let count = Int(lines[headerIndex][lines[headerIndex].index(after: countStart)...].dropLast(2)),
              count >= 0, count <= lines.count - headerIndex - 1 else {
            throw OCRFailure.languageInventoryUnavailable
        }
        let codes = Set(lines.dropFirst(headerIndex + 1).prefix(count))
        guard codes.count == count, !codes.contains("") else {
            throw OCRFailure.languageInventoryUnavailable
        }
        // Tesseract treats "+" as a separator and a leading "~" as an exclusion.
        return codes.subtracting(OCRLanguageCatalog.internalCodes)
            .filter { !$0.contains("+") && !$0.hasPrefix("~") }
    }

    @MainActor
    static func executeOCR(
        ocrArgs: [String],
        progress: (ProgressEvent) -> Void = { _ in },
        output: (String) -> Void
    ) async throws {
        guard let plugin = Bundle.main.url(forResource: "ocr_progress", withExtension: "py") else {
            throw OCRFailure.progressPluginUnavailable
        }
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        let worker = Task.detached(priority: .userInitiated) {
            defer { continuation.finish() }
            try run(#"ocrmypdf "$@""#, arguments: ["--plugin", plugin.path] + ocrArgs,
                    environmentOverrides: ["PYTHONDONTWRITEBYTECODE": "1"]) { continuation.yield($0) }
        }

        var pending = Data()
        for await data in stream {
            pending.append(data)
            while let newline = pending.firstIndex(of: 10) {
                let line = String(decoding: pending[...newline], as: UTF8.self)
                pending.removeSubrange(...newline)
                if let event = ProgressEvent.parse(line.trimmingCharacters(in: .newlines)) {
                    progress(event)
                } else {
                    output(line)
                }
            }
        }
        if !pending.isEmpty {
            output(String(decoding: pending, as: UTF8.self))
        }
        try await worker.value
    }

    private static func run(_ command: String, arguments: [String] = [],
                            environmentOverrides: [String: String] = [:], output: (Data) -> Void) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-ic", command, "sh"] + arguments

        var environment = ProcessInfo.processInfo.environment
        let paths = [environment["PATH"] ?? "", defaultPath].joined(separator: ":")
        var seen = Set<Substring>()
        environment["PATH"] = paths.split(separator: ":").filter { seen.insert($0).inserted }.joined(separator: ":")
        environment.merge(environmentOverrides) { _, override in override }
        process.environment = environment

        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        // Close the parent's writer so the reader sees EOF when the child exits.
        pipe.fileHandleForWriting.closeFile()
        while true {
            let data = pipe.fileHandleForReading.availableData
            guard !data.isEmpty else { break }
            output(data)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw OCRFailure.commandFailed(process.terminationStatus)
        }
    }
}
