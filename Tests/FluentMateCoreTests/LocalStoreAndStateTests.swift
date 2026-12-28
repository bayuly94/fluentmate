import Foundation
import Testing
@testable import FluentMateCore

private final class InMemoryStore: LocalStoring, @unchecked Sendable {
    var data = PersistedData()
    func load() -> PersistedData { data }
    func save(_ data: PersistedData) throws { self.data = data }
}

private final class InMemoryKeychain: APIKeyStoring, @unchecked Sendable {
    var key: String?
    init(key: String? = "fake-key") { self.key = key }
    func saveAPIKey(_ key: String) throws { self.key = key }
    func loadAPIKey() -> String? { key }
    func deleteAPIKey() throws { key = nil }
}

private struct MockAI: ConversationalAI {
    let response: AITurnResponse
    func sendTurn(
        apiKey: String,
        model: String,
        systemInstruction: String,
        history: [ChatMessage],
        userMessage: String
    ) async throws -> AITurnResponse {
        response
    }
}

struct LocalStoreAndStateTests {
    @Test func localStoreRoundTripsData() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fluentmate-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = LocalStore(fileURL: tempURL)
        var data = PersistedData()
        data.settings.level = .advanced
        data.mistakes.append(
            MistakeEntry(
                originalText: "I go yesterday",
                correctedText: "I went yesterday",
                explanationID: "Gunakan past tense.",
                grammarTopic: "Past Tense",
                scenarioTitle: "Daily Conversation"
            )
        )
        try store.save(data)

        let loaded = store.load()
        #expect(loaded.settings.level == .advanced)
        #expect(loaded.mistakes.count == 1)
        #expect(loaded.mistakes.first?.correctedText == "I went yesterday")
    }

    @MainActor
    @Test func appStateRecordsMistakesAndDeduplicatesVocab() async {
        let store = InMemoryStore()
        store.data.settings.provider = .geminiAPI
        let keychain = InMemoryKeychain(key: "abc")
        let mockResponse = AITurnResponse(
            reply: "Awesome! What did you buy?",
            hasCorrection: true,
            correctedText: "Yesterday I went to the mall.",
            naturalAlternative: "I went to the mall yesterday.",
            explanationID: "Gunakan 'went' untuk kejadian kemarin.",
            grammarTopic: "Past Tense",
            newVocabulary: [
                SuggestedVocab(word: "mall", meaningID: "pusat perbelanjaan", exampleSentence: "Let's meet at the mall."),
                SuggestedVocab(word: "Mall", meaningID: "duplikat", exampleSentence: "Duplicate entry.")
            ]
        )
        let state = AppState(store: store, keychain: keychain, aiClient: MockAI(response: mockResponse))

        await state.sendMessage("Yesterday I go to the mall.")

        #expect(state.mistakes.count == 1)
        #expect(state.mistakes.first?.grammarTopic == "Past Tense")
        #expect(state.vocab.count == 1)
        #expect(state.vocab.first?.word.lowercased() == "mall")
        #expect(state.activeMessages.count == 3) // starter + user + AI
    }
}
