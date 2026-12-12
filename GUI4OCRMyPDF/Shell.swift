//
//  ProcessShellCommand.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 18.12.22.
//  This will only work, if we disable sandbox

import Foundation

enum Shell {
    private static let defaultPath = "/opt/local/bin:/opt/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/X11/bin:/opt/homebrew/bin"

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
    static func executeOCR(ocrArgs: [String], output: (String) -> Void) async throws {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        let worker = Task.detached(priority: .userInitiated) {
            defer { continuation.finish() }
            try run(#"ocrmypdf "$@""#, arguments: ocrArgs) { continuation.yield($0) }
        }

        // Keep incomplete UTF-8 sequences until the next read.
        var pending = Data()
        for await data in stream {
            pending.append(data)
            if let message = String(data: pending, encoding: .utf8) {
                output(message)
                pending.removeAll(keepingCapacity: true)
            }
        }
        if !pending.isEmpty {
            output(String(decoding: pending, as: UTF8.self))
        }
        try await worker.value
    }

    private static func run(_ command: String, arguments: [String] = [], output: (Data) -> Void) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-ic", command, "sh"] + arguments

        var environment = ProcessInfo.processInfo.environment
        let paths = [environment["PATH"] ?? "", defaultPath].joined(separator: ":")
        var seen = Set<Substring>()
        environment["PATH"] = paths.split(separator: ":").filter { seen.insert($0).inserted }.joined(separator: ":")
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
