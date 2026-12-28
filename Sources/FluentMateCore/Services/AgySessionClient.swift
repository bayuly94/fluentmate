import Foundation

/// Manages a persistent `agy` session via NDJSON (`stream-json`) for low-latency Voice Call,
/// with automatic per-turn retry and graceful fallback to one-shot `AgyClient`.
public actor AgySessionClient {
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var lineBuffer: String = ""
    private var activeConfig: String = ""
    private var hasInitializedSession: Bool = false
    private var turnsInSession: Int = 0
    public static let maxTurnsPerSession: Int = 16

    private let fallbackClient = AgyClient()

    public init() {}

    public func warmup(executablePath: String, model: String) {
        let resolved = AgyClient.resolveExecutablePath(preferred: executablePath)
        guard FileManager.default.isExecutableFile(atPath: resolved) else {
            return
        }
        let configKey = "\(resolved)|\(model)"
        if process?.isRunning == true && activeConfig == configKey {
            return
        }
        stop()
        _ = try? startProcess(executablePath: resolved, model: model, configKey: configKey)
    }

    public func sendTurn(
        executablePath: String,
        model: String,
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) async throws -> AITurnResponse {
        let resolved = AgyClient.resolveExecutablePath(preferred: executablePath)
        guard FileManager.default.isExecutableFile(atPath: resolved) else {
            throw AgyError.executableNotFound(resolved)
        }

        let configKey = "\(resolved)|\(model)"
        // Periodically recycle long sessions to prevent context bloat and keep latency snappy
        if process?.isRunning != true || activeConfig != configKey || turnsInSession >= Self.maxTurnsPerSession {
            stop()
            do {
                try startProcess(executablePath: resolved, model: model, configKey: configKey)
            } catch {
                return try await fallbackClient.sendTurn(
                    executablePath: resolved,
                    model: model,
                    systemInstruction: systemInstruction,
                    history: history,
                    userMessage: userMessage
                )
            }
        }

        let prompt = Self.buildVoicePrompt(
            systemInstruction: systemInstruction,
            history: history,
            userMessage: userMessage,
            isFirstTurn: !hasInitializedSession
        )

        do {
            let replyText = try await sendNDJSONTurn(prompt: prompt, timeoutSeconds: 30)
            hasInitializedSession = true
            turnsInSession += 1
            let json = AgyClient.extractJSONObject(from: replyText)
            return try GeminiClient.decodeTurnResponse(from: json)
        } catch {
            // Restart session once cleanly instead of permanently disabling stream-json
            stop()
            do {
                try startProcess(executablePath: resolved, model: model, configKey: configKey)
                let fullPrompt = Self.buildVoicePrompt(
                    systemInstruction: systemInstruction,
                    history: history,
                    userMessage: userMessage,
                    isFirstTurn: true
                )
                let replyText = try await sendNDJSONTurn(prompt: fullPrompt, timeoutSeconds: 30)
                hasInitializedSession = true
                turnsInSession = 1
                let json = AgyClient.extractJSONObject(from: replyText)
                return try GeminiClient.decodeTurnResponse(from: json)
            } catch {
                stop()
                return try await fallbackClient.sendTurn(
                    executablePath: resolved,
                    model: model,
                    systemInstruction: systemInstruction,
                    history: history,
                    userMessage: userMessage
                )
            }
        }
    }

    public func stop() {
        try? stdinHandle?.close()
        stdinHandle = nil
        stdoutHandle = nil
        lineBuffer = ""
        activeConfig = ""
        hasInitializedSession = false
        turnsInSession = 0
        if let proc = process {
            if proc.isRunning {
                proc.terminate()
            }
            process = nil
        }
    }

    /// Uses the full system instruction + recent history on the first turn of a persistent
    /// session, then sends an ultra-fast voice-optimized turn prompt for minimal latency.
    public static func buildVoicePrompt(
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String,
        isFirstTurn: Bool
    ) -> String {
        if isFirstTurn {
            return AgyClient.buildPrompt(
                systemInstruction: systemInstruction,
                history: history,
                userMessage: userMessage
            ) + "\n\nVoice speed rule: Keep `reply` to 1-2 short natural spoken sentences and `newVocabulary` as []."
        }
        return [
            "Voice turn (be super fast & concise). Reply with ONLY one valid JSON object (no markdown):",
            #"{"reply":"1-2 short spoken EN sentences","replyTranslationID":"short ID translation","hasCorrection":false,"correctedText":null,"naturalAlternative":null,"explanationID":null,"grammarTopic":null,"newVocabulary":[]}"#,
            "Only set hasCorrection=true for clear grammar errors, with brief explanationID.",
            "User:",
            userMessage
        ].joined(separator: "\n")
    }

    /// Parses one NDJSON line emitted by `agy --output-format stream-json`.
    /// Returns the assistant text when a final/complete result is found, otherwise `nil`.
    public static func parseStreamJSONLine(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Standard result envelope: {"type":"result","result":"..."}
        if let type = obj["type"] as? String, type == "result" {
            if let result = obj["result"] as? String, !result.isEmpty {
                return result
            }
        }

        // Assistant message envelope: {"type":"assistant","message":{"content":[{"type":"text","text":"..."}]}}
        if let type = obj["type"] as? String, type == "assistant",
           let message = obj["message"] as? [String: Any],
           let content = message["content"] as? [[String: Any]] {
            let texts = content.compactMap { part -> String? in
                guard (part["type"] as? String) == "text" else { return nil }
                return part["text"] as? String
            }
            let joined = texts.joined()
            if !joined.isEmpty {
                return joined
            }
        }

        // Delta envelope fallback: {"type":"content_block_delta","delta":{"text":"..."}}
        if let type = obj["type"] as? String, type == "content_block_delta",
           let delta = obj["delta"] as? [String: Any],
           let text = delta["text"] as? String,
           text.contains("}") && text.contains("reply") {
            return text
        }

        // Direct JSON response matching our AITurnResponse schema
        if obj["reply"] is String && obj["hasCorrection"] is Bool {
            return trimmed
        }

        return nil
    }

    private func startProcess(executablePath: String, model: String, configKey: String) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)

        var args: [String] = [
            "--input-format", "stream-json",
            "--output-format", "stream-json",
            "--disable-slash-commands",
            "--effort", "low"
        ]
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedModel.isEmpty {
            args.append(contentsOf: ["--model", trimmedModel])
        }
        proc.arguments = args

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = "\(extraPaths):\(existing)"
        } else {
            env["PATH"] = extraPaths
        }
        proc.environment = env

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardInput = stdinPipe
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        try proc.run()

        self.process = proc
        self.stdinHandle = stdinPipe.fileHandleForWriting
        self.stdoutHandle = stdoutPipe.fileHandleForReading
        self.activeConfig = configKey
        self.lineBuffer = ""
        self.hasInitializedSession = false
    }

    private func sendNDJSONTurn(prompt: String, timeoutSeconds: TimeInterval) async throws -> String {
        guard let stdin = stdinHandle, let stdout = stdoutHandle else {
            throw AgyError.launchFailed("Pipe sesi agy tidak tersedia.")
        }

        let payload: [String: Any] = [
            "type": "user",
            "message": [
                "role": "user",
                "content": [
                    ["type": "text", "text": prompt]
                ]
            ]
        ]
        var data = try JSONSerialization.data(withJSONObject: payload)
        data.append(0x0A) // newline
        try stdin.write(contentsOf: data)

        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if let newlineRange = lineBuffer.range(of: "\n") {
                let line = String(lineBuffer[..<newlineRange.lowerBound])
                lineBuffer = String(lineBuffer[newlineRange.upperBound...])
                if let parsed = Self.parseStreamJSONLine(line) {
                    return parsed
                }
                continue
            }

            if process?.isRunning == false {
                throw AgyError.processFailed(exitCode: process?.terminationStatus ?? -1, stderr: "Sesi agy berakhir.")
            }

            let chunk = try await readAvailableChunk(from: stdout, deadline: deadline)
            if chunk.isEmpty {
                try await Task.sleep(for: .milliseconds(30))
                continue
            }
            if let str = String(data: chunk, encoding: .utf8) {
                lineBuffer.append(str)
            }
        }

        throw AgyError.launchFailed("Waktu tunggu sesi stream-json habis.")
    }

    private func readAvailableChunk(from handle: FileHandle, deadline: Date) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                if Date() >= deadline {
                    continuation.resume(returning: Data())
                    return
                }
                let data = handle.availableData
                continuation.resume(returning: data)
            }
        }
    }
}
