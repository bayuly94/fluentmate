import Foundation

public enum AgyError: LocalizedError, Sendable {
    case executableNotFound(String)
    case processFailed(exitCode: Int32, stderr: String)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let path):
            return "File `agy` tidak ditemukan di: \(path). Periksa path `agy` di Settings (⌘,)."
        case .processFailed(let exitCode, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.isEmpty {
                return "agy berhenti dengan kode error \(exitCode)."
            }
            return "agy gagal (\(exitCode)): \(detail)"
        case .launchFailed(let detail):
            return "Gagal menjalankan agy: \(detail)"
        }
    }
}

public final class AgyClient: Sendable {
    public init() {}

    public func sendTurn(
        executablePath: String,
        model: String,
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) async throws -> AITurnResponse {
        let resolvedPath = Self.resolveExecutablePath(preferred: executablePath)
        guard FileManager.default.isExecutableFile(atPath: resolvedPath) else {
            throw AgyError.executableNotFound(resolvedPath)
        }

        let prompt = Self.buildPrompt(
            systemInstruction: systemInstruction,
            history: history,
            userMessage: userMessage
        )

        var args: [String] = [
            "-p", prompt,
            "--output-format", "text",
            "--disable-slash-commands",
            "--effort", "low",
            "--print-timeout", "90s"
        ]

        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedModel.isEmpty {
            args.append(contentsOf: ["--model", trimmedModel])
        }

        let output = try await Self.runProcess(executablePath: resolvedPath, arguments: args)
        let jsonString = Self.extractJSONObject(from: output)
        return try GeminiClient.decodeTurnResponse(from: jsonString)
    }

    public static func resolveExecutablePath(preferred: String) -> String {
        let trimmed = preferred.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && FileManager.default.isExecutableFile(atPath: trimmed) {
            return trimmed
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) } ?? trimmed
    }

    public static func buildPrompt(
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) -> String {
        var lines: [String] = [
            systemInstruction,
            "",
            "Output rule: Reply with ONLY a single valid JSON object matching this exact structure (no markdown, no extra text before or after):",
            #"{"reply":"string","replyTranslationID":"string or null","hasCorrection":true,"correctedText":"string or null","naturalAlternative":"string or null","explanationID":"string or null","grammarTopic":"string or null","newVocabulary":[{"word":"string","meaningID":"string","exampleSentence":"string"}]}"#,
            ""
        ]

        let recentHistory = history.suffix(12)
        if !recentHistory.isEmpty {
            lines.append("Conversation history:")
            for msg in recentHistory {
                let speaker = msg.role == .user ? "User" : "Assistant"
                lines.append("\(speaker): \(msg.text)")
            }
            lines.append("")
        }

        lines.append("Latest User message:")
        lines.append(userMessage)
        return lines.joined(separator: "\n")
    }

    public static func extractJSONObject(from rawOutput: String) -> String {
        // Strip ANSI color escape codes if any
        let ansiPattern = #"\u001B\[[0-9;]*[A-Za-z]"#
        let cleaned = rawOutput.replacingOccurrences(of: ansiPattern, with: "", options: .regularExpression)

        // Find the outermost JSON object spanning from first '{' to last '}'
        if let start = cleaned.firstIndex(of: "{"),
           let end = cleaned.lastIndex(of: "}"),
           start <= end {
            return String(cleaned[start...end])
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func runProcess(executablePath: String, arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments

                // Ensure GUI app inherits common CLI binary paths for `agy`
                var env = ProcessInfo.processInfo.environment
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let extraPaths = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
                if let existing = env["PATH"], !existing.isEmpty {
                    env["PATH"] = "\(extraPaths):\(existing)"
                } else {
                    env["PATH"] = extraPaths
                }
                process.environment = env

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: AgyError.launchFailed(error.localizedDescription))
                    return
                }

                // Read stdout and stderr concurrently to avoid pipe deadlocks
                final class DataBox: @unchecked Sendable {
                    var value = Data()
                }
                let stdoutBox = DataBox()
                let stderrBox = DataBox()
                let group = DispatchGroup()

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stdoutBox.value = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    stderrBox.value = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                process.waitUntilExit()
                group.wait()

                let stdout = String(data: stdoutBox.value, encoding: .utf8) ?? ""
                let stderr = String(data: stderrBox.value, encoding: .utf8) ?? ""

                if process.terminationStatus == 0 {
                    continuation.resume(returning: stdout)
                } else {
                    let msg = stderr.isEmpty ? stdout : stderr
                    continuation.resume(throwing: AgyError.processFailed(exitCode: process.terminationStatus, stderr: msg))
                }
            }
        }
    }
}
