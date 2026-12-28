import Foundation
import Testing
@testable import FluentMateCore

final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

struct GeminiClientTests {
    @Test func decodeTurnResponseHandlesCodeFences() throws {
        let raw = """
        ```json
        {
          "reply": "Oh nice! What kind of fried rice did you eat?",
          "hasCorrection": true,
          "correctedText": "Yesterday I went to the office and ate fried rice.",
          "naturalAlternative": "I went to the office yesterday and had some fried rice.",
          "explanationID": "Karena menceritakan kejadian kemarin (yesterday), gunakan past tense: 'go' menjadi 'went' dan 'eat' menjadi 'ate'.",
          "grammarTopic": "Past Tense",
          "newVocabulary": [
            {
              "word": "fried rice",
              "meaningID": "nasi goreng",
              "exampleSentence": "I love eating spicy fried rice for dinner."
            }
          ]
        }
        ```
        """

        let decoded = try GeminiClient.decodeTurnResponse(from: raw)
        #expect(decoded.hasCorrection == true)
        #expect(decoded.grammarTopic == "Past Tense")
        #expect(decoded.newVocabulary.count == 1)
        #expect(decoded.newVocabulary.first?.word == "fried rice")
    }

    @Test func sendTurnRejectsMissingAPIKey() async {
        let client = GeminiClient()
        await #expect(throws: GeminiError.self) {
            try await client.sendTurn(
                apiKey: "   ",
                model: "gemini-3.8-flash",
                systemInstruction: "sys",
                history: [],
                userMessage: "hello"
            )
        }
    }

    @Test func sendTurnParsesValidResponseAndSendsHeader() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)

        let turnJSON = """
        {"reply":"Sounds great!","hasCorrection":false,"correctedText":null,"naturalAlternative":null,"explanationID":null,"grammarTopic":null,"newVocabulary":[]}
        """
        let envelope: [String: Any] = [
            "candidates": [
                ["content": ["parts": [["text": turnJSON]]]]
            ]
        ]
        let responseData = try JSONSerialization.data(withJSONObject: envelope)

        MockURLProtocol.handler = { request in
            #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "test-key-123")
            #expect(request.url?.absoluteString.contains("gemini-3.8-flash:generateContent") == true)
            let http = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (http, responseData)
        }

        let client = GeminiClient(session: session)
        let result = try await client.sendTurn(
            apiKey: "test-key-123",
            model: "gemini-3.8-flash",
            systemInstruction: "Be helpful",
            history: [],
            userMessage: "I had a great day!"
        )

        #expect(result.reply == "Sounds great!")
        #expect(result.hasCorrection == false)
    }
}
