import Foundation
import Testing
@testable import FluentMateCore

struct AgySessionClientTests {
    @Test func parseResultEnvelope() throws {
        let line = #"{"type":"result","result":"{\"reply\":\"Hi!\",\"hasCorrection\":false,\"newVocabulary\":[]}"}"#
        let parsed = AgySessionClient.parseStreamJSONLine(line)
        #expect(parsed != nil)
        let decoded = try GeminiClient.decodeTurnResponse(from: parsed!)
        #expect(decoded.reply == "Hi!")
        #expect(decoded.hasCorrection == false)
    }

    @Test func parseAssistantMessageEnvelope() throws {
        let line = #"{"type":"assistant","message":{"content":[{"type":"text","text":"{\"reply\":\"Hello!\",\"hasCorrection\":true,\"correctedText\":\"I went home.\",\"explanationID\":\"Pakai past tense.\",\"grammarTopic\":\"Past Tense\",\"newVocabulary\":[]}"}]}}"#
        let parsed = AgySessionClient.parseStreamJSONLine(line)
        #expect(parsed != nil)
        let decoded = try GeminiClient.decodeTurnResponse(from: parsed!)
        #expect(decoded.hasCorrection == true)
        #expect(decoded.correctedText == "I went home.")
    }

    @Test func ignoresNonJSONBannerLines() {
        #expect(AgySessionClient.parseStreamJSONLine("Starting agy...") == nil)
        #expect(AgySessionClient.parseStreamJSONLine("") == nil)
    }

    @Test func parseContentBlockDeltaEnvelope() {
        let line = #"{"type":"content_block_delta","delta":{"text":"{\"reply\":\"Great!\",\"hasCorrection\":false,\"newVocabulary\":[]}"}}"#
        let parsed = AgySessionClient.parseStreamJSONLine(line)
        #expect(parsed != nil)
        #expect(parsed?.contains("Great!") == true)
    }

    @Test func compactVoicePromptIsShorterOnFollowUpTurns() {
        let full = AgySessionClient.buildVoicePrompt(
            systemInstruction: "You are a very detailed English tutor with lots of instructions.",
            history: [ChatMessage(role: .user, text: "Hello")],
            userMessage: "How are you?",
            isFirstTurn: true
        )
        let compact = AgySessionClient.buildVoicePrompt(
            systemInstruction: "You are a very detailed English tutor with lots of instructions.",
            history: [ChatMessage(role: .user, text: "Hello")],
            userMessage: "How are you?",
            isFirstTurn: false
        )
        #expect(compact.count < full.count)
        #expect(compact.contains("How are you?"))
    }
}
