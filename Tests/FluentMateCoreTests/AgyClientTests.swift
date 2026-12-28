import Foundation
import Testing
@testable import FluentMateCore

struct AgyClientTests {
    @Test func extractJSONObjectStripsBannersAndANSI() throws {
        let raw = """
        \u{001B}[32mStarting agy...\u{001B}[0m
        {"reply":"Great! What did you do?","hasCorrection":false,"correctedText":null,"naturalAlternative":null,"explanationID":null,"grammarTopic":null,"newVocabulary":[]}
        """

        let json = AgyClient.extractJSONObject(from: raw)
        let decoded = try GeminiClient.decodeTurnResponse(from: json)
        #expect(decoded.reply == "Great! What did you do?")
        #expect(decoded.hasCorrection == false)
    }

    @Test func buildPromptIncludesHistoryAndLatestMessage() {
        let history = [
            ChatMessage(role: .assistant, text: "Hey! How are you?"),
            ChatMessage(role: .user, text: "I am fine.")
        ]
        let prompt = AgyClient.buildPrompt(
            systemInstruction: "Be a tutor.",
            history: history,
            userMessage: "Yesterday I go home."
        )

        #expect(prompt.contains("Assistant: Hey! How are you?"))
        #expect(prompt.contains("User: I am fine."))
        #expect(prompt.contains("replyTranslationID"))
        #expect(prompt.contains("Latest User message:\nYesterday I go home."))
    }

    @Test func legacyMgyProviderDecodesAsAgy() throws {
        let json = #"{"provider":"mgy","mgyPath":"/old/mgy","mgyMode":"best","mgyModel":""}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(decoded.provider == .agy)
        #expect(decoded.agyPath == "/Users/macbookpro/.local/bin/agy")
        #expect(decoded.closeToTray == true)
        #expect(decoded.showNotchLiveActivity == true)
        #expect(decoded.showTranslationInNotch == true)
    }

    @Test func decodesReplyTranslationIDWhenPresent() throws {
        let json = #"{"reply":"How was your day?","replyTranslationID":"Bagaimana harimu?","hasCorrection":false,"newVocabulary":[]}"#
        let decoded = try GeminiClient.decodeTurnResponse(from: json)
        #expect(decoded.reply == "How was your day?")
        #expect(decoded.replyTranslationID == "Bagaimana harimu?")
    }
}
