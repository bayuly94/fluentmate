import Foundation

private actor TTSAudioCache {
    private var storage: [String: Data] = [:]
    private var order: [String] = []
    private let maxEntries: Int = 64

    func get(_ key: String) -> Data? {
        storage[key]
    }

    func set(_ key: String, data: Data) {
        if storage[key] != nil {
            order.removeAll { $0 == key }
        }
        storage[key] = data
        order.append(key)
        while order.count > maxEntries {
            let evicted = order.removeFirst()
            storage.removeValue(forKey: evicted)
        }
    }
}

public final class GeminiTTSClient: Sendable {
    private let session: URLSession
    private let baseURL: String
    private let cache = TTSAudioCache()

    public init(
        session: URLSession = .shared,
        baseURL: String = "https://generativelanguage.googleapis.com/v1beta/models"
    ) {
        self.session = session
        self.baseURL = baseURL
    }

    public static func cacheKey(model: String, voice: GeminiVoice, text: String) -> String {
        let normalizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(model)|\(voice.rawValue)|\(normalizedText)"
    }

    public static func candidateModels(preferred: String) -> [String] {
        let cleanPreferred = preferred.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbacks = [
            "gemini-3.8-flash-tts",
            "gemini-3.8-flash-lite-tts",
            "gemini-2.5-flash-preview-tts"
        ]
        var result: [String] = []
        for candidate in ([cleanPreferred] + fallbacks) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !result.contains(trimmed) else { continue }
            result.append(trimmed)
        }
        return result
    }

    public func synthesize(
        text: String,
        voice: GeminiVoice,
        model: String,
        apiKey: String
    ) async throws -> Data {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiError.missingAPIKey
        }

        let key = Self.cacheKey(model: model, voice: voice, text: text)
        if let cached = await cache.get(key) {
            return cached
        }

        let models = Self.candidateModels(preferred: model)
        var lastError: Error = GeminiError.emptyResponse

        for modelName in models {
            do {
                let wav = try await synthesizeSingleModel(
                    text: text,
                    voice: voice,
                    modelName: modelName,
                    apiKey: trimmedKey
                )
                await cache.set(key, data: wav)
                return wav
            } catch GeminiError.httpError(let code, let message) where code == 404 {
                lastError = GeminiError.httpError(statusCode: code, message: "Model \(modelName): \(message)")
                continue
            } catch {
                throw error
            }
        }

        throw lastError
    }

    private func synthesizeSingleModel(
        text: String,
        voice: GeminiVoice,
        modelName: String,
        apiKey: String
    ) async throws -> Data {
        guard let encodedModel = modelName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(baseURL)/\(encodedModel):generateContent") else {
            throw GeminiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 30

        let body: [String: Any] = [
            "contents": [
                [
                    "parts": [["text": text]]
                ]
            ],
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": [
                    "voiceConfig": [
                        "prebuiltVoiceConfig": [
                            "voiceName": voice.rawValue
                        ]
                    ]
                ]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GeminiError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw GeminiError.networkError("Respons HTTP tidak valid.")
        }

        guard (200...299).contains(http.statusCode) else {
            let errMessage = Self.extractErrorMessage(from: data) ?? ""
            throw GeminiError.httpError(statusCode: http.statusCode, message: errMessage)
        }

        let decoded: GeminiTTSResponse
        do {
            decoded = try JSONDecoder().decode(GeminiTTSResponse.self, from: data)
        } catch {
            throw GeminiError.decodingFailed(error.localizedDescription)
        }

        guard let inlineData = decoded.candidates?.first?.content?.parts?.compactMap(\.inlineData).first,
              let audioData = Data(base64Encoded: inlineData.data) else {
            throw GeminiError.emptyResponse
        }

        let mime = (inlineData.mimeType ?? "").lowercased()
        if mime.contains("wav") {
            return audioData
        }
        let sampleRate = Self.parseSampleRate(from: mime) ?? 24000
        return Self.wrapPCMAsWAV(pcmData: audioData, sampleRate: sampleRate, channels: 1, bitsPerSample: 16)
    }

    public static func parseSampleRate(from mimeType: String) -> UInt32? {
        guard let range = mimeType.range(of: "rate=", options: .caseInsensitive) else {
            return nil
        }
        let suffix = mimeType[range.upperBound...]
        let digits = suffix.prefix { $0.isNumber }
        return UInt32(digits)
    }

    /// Wraps raw little-endian linear PCM audio bytes in a standard 44-byte RIFF/WAV header
    /// so `AVAudioPlayer` can play Gemini TTS output directly from memory.
    public static func wrapPCMAsWAV(
        pcmData: Data,
        sampleRate: UInt32 = 24000,
        channels: UInt16 = 1,
        bitsPerSample: UInt16 = 16
    ) -> Data {
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)
        let dataSize = UInt32(pcmData.count)
        let chunkSize = 36 + dataSize

        var wav = Data(capacity: 44 + pcmData.count)
        wav.append("RIFF".data(using: .ascii)!)
        wav.appendLE(chunkSize)
        wav.append("WAVE".data(using: .ascii)!)
        wav.append("fmt ".data(using: .ascii)!)
        wav.appendLE(UInt32(16)) // PCM subchunk size
        wav.appendLE(UInt16(1))  // PCM format
        wav.appendLE(channels)
        wav.appendLE(sampleRate)
        wav.appendLE(byteRate)
        wav.appendLE(blockAlign)
        wav.appendLE(bitsPerSample)
        wav.append("data".data(using: .ascii)!)
        wav.appendLE(dataSize)
        wav.append(pcmData)
        return wav
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = obj["error"] as? [String: Any],
              let message = error["message"] as? String else {
            return nil
        }
        return message
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { bytes in
            append(contentsOf: bytes)
        }
    }
}

private struct GeminiTTSResponse: Decodable {
    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable {
                struct InlineData: Decodable {
                    let mimeType: String?
                    let data: String
                }
                let inlineData: InlineData?
            }
            let parts: [Part]?
        }
        let content: Content?
    }
    let candidates: [Candidate]?
}
