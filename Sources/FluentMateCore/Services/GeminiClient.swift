import Foundation

public enum GeminiError: LocalizedError, Sendable {
    case missingAPIKey
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case decodingFailed(String)
    case networkError(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "API key Gemini belum diisi. Buka Settings (⌘,) untuk memasukkan API key Anda."
        case .invalidURL:
            return "URL endpoint Gemini tidak valid. Periksa nama model di Settings."
        case .httpError(let statusCode, let message):
            if statusCode == 400 || statusCode == 401 || statusCode == 403 {
                return "API key atau permintaan ditolak (\(statusCode)). Periksa kembali API key di Settings. \(message)"
            }
            if statusCode == 429 {
                return "Batas penggunaan (rate limit) Gemini tercapai. Tunggu sebentar lalu coba lagi."
            }
            return "Terjadi kesalahan dari Gemini (\(statusCode)): \(message)"
        case .emptyResponse:
            return "Gemini tidak mengembalikan respons. Silakan coba lagi."
        case .decodingFailed(let detail):
            return "Gagal membaca format balasan AI: \(detail)"
        case .networkError(let detail):
            return "Koneksi ke Gemini gagal: \(detail)"
        }
    }
}

public protocol ConversationalAI: Sendable {
    func sendTurn(
        apiKey: String,
        model: String,
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) async throws -> AITurnResponse
}

public final class GeminiClient: ConversationalAI, Sendable {
    private let session: URLSession
    private let baseURL: String

    public init(
        session: URLSession = .shared,
        baseURL: String = "https://generativelanguage.googleapis.com/v1beta/models"
    ) {
        self.session = session
        self.baseURL = baseURL
    }

    public func sendTurn(
        apiKey: String,
        model: String,
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) async throws -> AITurnResponse {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiError.missingAPIKey
        }

        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = cleanModel.isEmpty ? "gemini-3.8-flash" : cleanModel

        guard let encodedModel = modelName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(baseURL)/\(encodedModel):generateContent") else {
            throw GeminiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 45

        var contents: [[String: Any]] = history.suffix(20).map { msg in
            [
                "role": msg.role == .user ? "user" : "model",
                "parts": [["text": msg.text]]
            ]
        }
        contents.append([
            "role": "user",
            "parts": [["text": userMessage]]
        ])

        let body: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": systemInstruction]]
            ],
            "contents": contents,
            "generationConfig": [
                "temperature": 0.6,
                "responseMimeType": "application/json",
                "responseSchema": Self.makeResponseSchema()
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

        let envelope: GeminiGenerateResponse
        do {
            envelope = try JSONDecoder().decode(GeminiGenerateResponse.self, from: data)
        } catch {
            throw GeminiError.decodingFailed(error.localizedDescription)
        }

        guard let text = envelope.candidates?.first?.content?.parts?.first?.text,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GeminiError.emptyResponse
        }

        return try Self.decodeTurnResponse(from: text)
    }

    public static func decodeTurnResponse(from rawText: String) throws -> AITurnResponse {
        let cleaned = stripCodeFence(rawText)
        guard let data = cleaned.data(using: .utf8) else {
            throw GeminiError.decodingFailed("Teks respons tidak bisa dibaca sebagai UTF-8.")
        }
        do {
            return try JSONDecoder().decode(AITurnResponse.self, from: data)
        } catch {
            throw GeminiError.decodingFailed(error.localizedDescription)
        }
    }

    private static func stripCodeFence(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let firstNewline = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: firstNewline)...])
            }
            if trimmed.hasSuffix("```") {
                trimmed = String(trimmed.dropLast(3))
            }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = obj["error"] as? [String: Any],
              let message = error["message"] as? String else {
            return nil
        }
        return message
    }

    public func listAvailableModels(apiKey: String) async throws -> [String] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiError.missingAPIKey
        }
        guard let url = URL(string: "\(baseURL)?pageSize=100") else {
            throw GeminiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 20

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

        let decoded: GeminiModelsResponse
        do {
            decoded = try JSONDecoder().decode(GeminiModelsResponse.self, from: data)
        } catch {
            throw GeminiError.decodingFailed(error.localizedDescription)
        }

        return (decoded.models ?? [])
            .filter { model in
                (model.supportedGenerationMethods ?? []).contains("generateContent")
            }
            .map { model in
                model.name.replacingOccurrences(of: "models/", with: "")
            }
            .filter { $0.hasPrefix("gemini") }
            .sorted()
    }

    private static func makeResponseSchema() -> [String: Any] {
        [
            "type": "OBJECT",
            "properties": [
                "reply": ["type": "STRING"],
                "replyTranslationID": ["type": "STRING", "nullable": true],
                "hasCorrection": ["type": "BOOLEAN"],
                "correctedText": ["type": "STRING", "nullable": true],
                "naturalAlternative": ["type": "STRING", "nullable": true],
                "explanationID": ["type": "STRING", "nullable": true],
                "grammarTopic": ["type": "STRING", "nullable": true],
                "newVocabulary": [
                    "type": "ARRAY",
                    "items": [
                        "type": "OBJECT",
                        "properties": [
                            "word": ["type": "STRING"],
                            "meaningID": ["type": "STRING"],
                            "exampleSentence": ["type": "STRING"]
                        ],
                        "required": ["word", "meaningID", "exampleSentence"]
                    ]
                ]
            ],
            "required": ["reply", "hasCorrection", "newVocabulary"]
        ]
    }
}

private struct GeminiModelsResponse: Decodable {
    struct ModelInfo: Decodable {
        let name: String
        let supportedGenerationMethods: [String]?
    }
    let models: [ModelInfo]?
}

private struct GeminiGenerateResponse: Decodable {
    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable {
                let text: String?
            }
            let parts: [Part]?
        }
        let content: Content?
    }
    let candidates: [Candidate]?
}
