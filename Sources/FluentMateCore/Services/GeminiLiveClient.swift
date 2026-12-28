import Foundation

public enum GeminiLiveEvent: Sendable, Equatable {
    case connected
    case audioChunk(Data)
    case inputTranscript(String)
    case outputTranscript(String)
    case interrupted
    case turnComplete
    case error(String)
    case disconnected
}

/// Full-duplex WebSocket client for the Gemini Multimodal Live API (`BidiGenerateContent`).
/// Streams 16kHz PCM microphone audio upstream and receives 24kHz PCM audio + live transcripts downstream.
public actor GeminiLiveClient {
    private var webSocketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var session: URLSession
    private var continuation: AsyncStream<GeminiLiveEvent>.Continuation?

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func connect(
        apiKey: String,
        model: String,
        voice: GeminiVoice,
        systemInstruction: String
    ) -> AsyncStream<GeminiLiveEvent> {
        disconnect()

        return AsyncStream { continuation in
            self.continuation = continuation

            let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty,
                  let encodedKey = trimmedKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=\(encodedKey)") else {
                continuation.yield(.error("API key Gemini belum diatur."))
                continuation.yield(.disconnected)
                continuation.finish()
                return
            }

            let task = self.session.webSocketTask(with: url)
            self.webSocketTask = task
            task.resume()

            self.receiveTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let setupPayload = Self.buildSetupPayload(
                        model: model,
                        voice: voice,
                        systemInstruction: systemInstruction
                    )
                    let setupData = try JSONSerialization.data(withJSONObject: setupPayload)
                    let setupText = String(data: setupData, encoding: .utf8) ?? "{}"
                    try await task.send(.string(setupText))
                    await self.emit(.connected)
                    await self.receiveLoop(task: task)
                } catch {
                    await self.emit(.error("Koneksi Gemini Live gagal: \(error.localizedDescription)"))
                    await self.emit(.disconnected)
                    await self.finishStream()
                }
            }
        }
    }

    public func sendAudioChunk(_ pcm16kData: Data) async {
        guard let task = webSocketTask, !pcm16kData.isEmpty else { return }
        let base64 = pcm16kData.base64EncodedString()
        let payload: [String: Any] = [
            "realtimeInput": [
                "mediaChunks": [
                    [
                        "mimeType": "audio/pcm;rate=16000",
                        "data": base64
                    ]
                ]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else {
            return
        }
        try? await task.send(.string(text))
    }

    public func disconnect() {
        receiveTask?.cancel()
        receiveTask = nil
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        continuation?.finish()
        continuation = nil
    }

    private func emit(_ event: GeminiLiveEvent) {
        continuation?.yield(event)
    }

    private func finishStream() {
        continuation?.finish()
        continuation = nil
    }

    private func receiveLoop(task: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await task.receive()
                let data: Data
                switch message {
                case .string(let text):
                    guard let utf8 = text.data(using: .utf8) else { continue }
                    data = utf8
                case .data(let raw):
                    data = raw
                @unknown default:
                    continue
                }
                for event in Self.parseServerMessage(data) {
                    emit(event)
                }
            } catch {
                if !Task.isCancelled {
                    emit(.error("Sesi Live terputus: \(error.localizedDescription)"))
                }
                break
            }
        }
        emit(.disconnected)
        finishStream()
    }

    public static func buildSetupPayload(
        model: String,
        voice: GeminiVoice,
        systemInstruction: String
    ) -> [String: Any] {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedModel: String
        if trimmedModel.isEmpty {
            normalizedModel = "models/gemini-2.5-flash-native-audio-preview-12-2025"
        } else if trimmedModel.hasPrefix("models/") {
            normalizedModel = trimmedModel
        } else {
            normalizedModel = "models/\(trimmedModel)"
        }

        return [
            "setup": [
                "model": normalizedModel,
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": [
                        "voiceConfig": [
                            "prebuiltVoiceConfig": [
                                "voiceName": voice.rawValue
                            ]
                        ]
                    ]
                ],
                "systemInstruction": [
                    "parts": [
                        ["text": systemInstruction]
                    ]
                ],
                "inputAudioTranscription": [:] as [String: Any],
                "outputAudioTranscription": [:] as [String: Any]
            ]
        ]
    }

    public static func parseServerMessage(_ data: Data) -> [GeminiLiveEvent] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        var events: [GeminiLiveEvent] = []

        guard let serverContent = obj["serverContent"] as? [String: Any] else {
            return events
        }

        if (serverContent["interrupted"] as? Bool) == true {
            events.append(.interrupted)
        }

        if let inputTranscription = serverContent["inputTranscription"] as? [String: Any],
           let text = inputTranscription["text"] as? String,
           !text.isEmpty {
            events.append(.inputTranscript(text))
        }

        if let outputTranscription = serverContent["outputTranscription"] as? [String: Any],
           let text = outputTranscription["text"] as? String,
           !text.isEmpty {
            events.append(.outputTranscript(text))
        }

        if let modelTurn = serverContent["modelTurn"] as? [String: Any],
           let parts = modelTurn["parts"] as? [[String: Any]] {
            for part in parts {
                if let inlineData = part["inlineData"] as? [String: Any],
                   let base64 = inlineData["data"] as? String,
                   let audioData = Data(base64Encoded: base64),
                   !audioData.isEmpty {
                    events.append(.audioChunk(audioData))
                }
            }
        }

        if (serverContent["turnComplete"] as? Bool) == true {
            events.append(.turnComplete)
        }

        return events
    }
}
