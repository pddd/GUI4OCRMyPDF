import Foundation

extension Shell {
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

        var pageCounts: (completed: Int, total: Int)? {
            guard unit == "page", let total, let pageTotal = Int(exactly: total),
                  pageTotal > 0, current.isFinite else { return nil }
            let completed = Int(min(total, max(0, current.rounded(.down))))
            return (completed, pageTotal)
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

    nonisolated static func parseInstalledLanguages(_ output: String) throws -> Set<String> {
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

    static func executeOCR(
        ocrArgs: [String],
        progress: (ProgressEvent) -> Void = { _ in },
        output: (String) -> Void
    ) async throws {
        guard let plugin = Bundle.main.url(forResource: "ocr_progress", withExtension: "py") else {
            throw OCRFailure.progressPluginUnavailable
        }

        do {
            try await executeOCR(
                arguments: ["--plugin", plugin.path] + ocrArgs,
                environmentOverrides: ["PYTHONDONTWRITEBYTECODE": "1"]
            ) { line in
                if let event = ProgressEvent.parse(line.trimmingCharacters(in: .newlines)) {
                    progress(event)
                } else {
                    output(line)
                }
            }
        } catch let error as CommandFailure {
            throw OCRFailure.commandFailed(error.status)
        }
    }
}
