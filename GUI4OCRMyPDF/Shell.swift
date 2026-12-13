//
//  ProcessShellCommand.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 18.12.22.
//  This will only work, if we disable sandbox

import Foundation

@MainActor
enum Shell {
    private nonisolated static let defaultPath = "/opt/local/bin:/opt/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/opt/X11/bin:/opt/homebrew/bin"

    struct CommandFailure: LocalizedError {
        let status: Int32

        var errorDescription: String? { "OCRmyPDF exited with status \(status)." }
    }

    static func executeOCR(
        arguments: [String],
        environmentOverrides: [String: String] = [:],
        output: (String) -> Void
    ) async throws {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        let worker = Task.detached(priority: .userInitiated) {
            defer { continuation.finish() }
            try run(#"ocrmypdf "$@""#, arguments: arguments, environmentOverrides: environmentOverrides) {
                continuation.yield($0)
            }
        }

        var pending = Data()
        for await data in stream {
            pending.append(data)
            while let newline = pending.firstIndex(of: 10) {
                output(String(decoding: pending[...newline], as: UTF8.self))
                pending.removeSubrange(...newline)
            }
        }
        if !pending.isEmpty { output(String(decoding: pending, as: UTF8.self)) }
        try await worker.value
    }

    nonisolated static func run(
        _ command: String,
        arguments: [String] = [],
        environmentOverrides: [String: String] = [:],
        output: (Data) -> Void
    ) throws {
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
            throw CommandFailure(status: process.terminationStatus)
        }
    }
}
