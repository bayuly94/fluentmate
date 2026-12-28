import Foundation
import Observation

public enum SidebarDestination: Hashable, Sendable {
    case scenario(String)
    case mistakes
    case vocabulary
}

@MainActor
@Observable
public final class AppState {
    public var settings: AppSettings
    public var customScenarios: [Scenario]
    public var conversations: [String: [ChatMessage]]
    public var mistakes: [MistakeEntry]
    public var vocab: [VocabEntry]

    public var selection: SidebarDestination = .scenario(Scenario.dailyConversation.id)
    public var isSending: Bool = false
    public var errorMessage: String?
    public var hasAPIKey: Bool = false

    public var onSpeakText: ((String) -> Void)?
    public var onSpeakWithTranslation: ((_ text: String, _ translationID: String?) -> Void)?

    private let store: LocalStoring
    private let keychain: APIKeyStoring
    private let aiClient: ConversationalAI
    private let agyClient: AgyClient
    private let agySessionClient: AgySessionClient

    public init(
        store: LocalStoring = LocalStore(),
        keychain: APIKeyStoring = KeychainStore(),
        aiClient: ConversationalAI = GeminiClient(),
        agyClient: AgyClient = AgyClient(),
        agySessionClient: AgySessionClient = AgySessionClient()
    ) {
        self.store = store
        self.keychain = keychain
        self.aiClient = aiClient
        self.agyClient = agyClient
        self.agySessionClient = agySessionClient

        let persisted = store.load()
        self.settings = persisted.settings
        self.customScenarios = persisted.customScenarios
        self.conversations = persisted.conversations
        self.mistakes = persisted.mistakes
        self.vocab = persisted.vocab
        self.hasAPIKey = (keychain.loadAPIKey() != nil)

        ensureStarterMessage(for: .dailyConversation)
    }

    public var isReadyToChat: Bool {
        switch settings.provider {
        case .agy:
            let resolved = AgyClient.resolveExecutablePath(preferred: settings.agyPath)
            return FileManager.default.isExecutableFile(atPath: resolved)
        case .geminiAPI:
            return hasAPIKey
        }
    }

    public var providerStatusText: String {
        switch settings.provider {
        case .agy:
            let model = settings.agyModel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !isReadyToChat { return "agy tidak ditemukan" }
            return model.isEmpty ? "agy siap" : "agy siap (\(model))"
        case .geminiAPI:
            return hasAPIKey ? "Gemini API terhubung" : "API key belum diatur"
        }
    }

    public var allScenarios: [Scenario] {
        Scenario.presets + customScenarios
    }

    public var activeScenario: Scenario {
        if case .scenario(let id) = selection,
           let match = allScenarios.first(where: { $0.id == id }) {
            return match
        }
        return .dailyConversation
    }

    public var activeMessages: [ChatMessage] {
        conversations[activeScenario.id] ?? []
    }

    public func selectScenario(_ scenario: Scenario) {
        selection = .scenario(scenario.id)
        errorMessage = nil
        ensureStarterMessage(for: scenario)
    }

    public func addCustomScenario(topic: String) {
        let scenario = Scenario.custom(topic: topic)
        if !customScenarios.contains(where: { $0.id == scenario.id }) {
            customScenarios.append(scenario)
        }
        selectScenario(scenario)
        persist()
    }

    public func removeCustomScenario(_ scenario: Scenario) {
        customScenarios.removeAll { $0.id == scenario.id }
        conversations.removeValue(forKey: scenario.id)
        if selection == .scenario(scenario.id) {
            selectScenario(.dailyConversation)
        }
        persist()
    }

    public func resetActiveConversation() {
        let scenario = activeScenario
        conversations[scenario.id] = [
            ChatMessage(role: .assistant, text: scenario.starterMessage)
        ]
        errorMessage = nil
        persist()
    }

    public func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        persist()
    }

    public func setLevel(_ level: ProficiencyLevel) {
        settings.level = level
        persist()
    }

    public func toggleAutoSpeak() {
        settings.autoSpeak.toggle()
        persist()
    }

    public func saveAPIKey(_ key: String) throws {
        try keychain.saveAPIKey(key)
        hasAPIKey = (keychain.loadAPIKey() != nil)
        errorMessage = nil
    }

    public func loadAPIKey() -> String {
        keychain.loadAPIKey() ?? ""
    }

    public func warmupVoiceSession() {
        guard settings.provider == .agy else { return }
        let path = settings.agyPath
        let model = settings.agyModel
        let session = agySessionClient
        Task {
            await session.warmup(executablePath: path, model: model)
        }
    }

    public func stopVoiceSession() {
        let session = agySessionClient
        Task {
            await session.stop()
        }
    }

    public func sendMessage(_ rawText: String) async {
        let response = await sendTurnInternal(rawText, useVoiceSession: false)
        if let response, settings.autoSpeak {
            if let onSpeakWithTranslation {
                onSpeakWithTranslation(response.reply, response.replyTranslationID)
            } else {
                onSpeakText?(response.reply)
            }
        }
    }

    /// Sends a turn for Realtime Voice Conversation using the persistent `agy` session
    /// and returns the structured `AITurnResponse` so the voice controller manages TTS timing.
    public func sendVoiceTurn(_ rawText: String) async -> AITurnResponse? {
        await sendTurnInternal(rawText, useVoiceSession: true)
    }

    private func sendTurnInternal(_ rawText: String, useVoiceSession: Bool) async -> AITurnResponse? {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending else { return nil }

        let apiKey: String
        if settings.provider == .geminiAPI {
            guard let storedKey = keychain.loadAPIKey(), !storedKey.isEmpty else {
                errorMessage = GeminiError.missingAPIKey.localizedDescription
                return nil
            }
            apiKey = storedKey
        } else {
            apiKey = ""
        }

        let scenario = activeScenario
        let history = conversations[scenario.id] ?? []

        let userMsg = ChatMessage(role: .user, text: text)
        var updatedMessages = history
        updatedMessages.append(userMsg)
        conversations[scenario.id] = updatedMessages
        isSending = true
        errorMessage = nil

        let systemInstruction = PromptBuilder.buildSystemInstruction(
            scenario: scenario,
            level: settings.level,
            strictness: settings.strictness
        )

        var resultResponse: AITurnResponse?

        do {
            let response: AITurnResponse
            switch settings.provider {
            case .agy:
                if useVoiceSession {
                    response = try await agySessionClient.sendTurn(
                        executablePath: settings.agyPath,
                        model: settings.agyModel,
                        systemInstruction: systemInstruction,
                        history: history,
                        userMessage: text
                    )
                } else {
                    response = try await agyClient.sendTurn(
                        executablePath: settings.agyPath,
                        model: settings.agyModel,
                        systemInstruction: systemInstruction,
                        history: history,
                        userMessage: text
                    )
                }
            case .geminiAPI:
                response = try await aiClient.sendTurn(
                    apiKey: apiKey,
                    model: settings.model,
                    systemInstruction: systemInstruction,
                    history: history,
                    userMessage: text
                )
            }

            // Attach correction to the user message we just sent
            if var currentList = conversations[scenario.id],
               let idx = currentList.firstIndex(where: { $0.id == userMsg.id }) {
                let correction = MessageCorrection(
                    hasCorrection: response.hasCorrection,
                    originalText: text,
                    correctedText: response.correctedText,
                    naturalAlternative: response.naturalAlternative,
                    explanationID: response.explanationID,
                    grammarTopic: response.grammarTopic
                )
                currentList[idx].correction = correction
                conversations[scenario.id] = currentList
            }

            // Append AI reply
            let aiMsg = ChatMessage(
                role: .assistant,
                text: response.reply,
                translationID: response.replyTranslationID,
                suggestedVocab: response.newVocabulary
            )
            var withAI = conversations[scenario.id] ?? []
            withAI.append(aiMsg)
            conversations[scenario.id] = withAI

            // Record mistake automatically
            if response.hasCorrection,
               let corrected = response.correctedText,
               !corrected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let entry = MistakeEntry(
                    originalText: text,
                    correctedText: corrected,
                    naturalAlternative: response.naturalAlternative,
                    explanationID: response.explanationID ?? "Periksa perbaikan kalimat di atas.",
                    grammarTopic: response.grammarTopic?.isEmpty == false ? response.grammarTopic! : "General",
                    scenarioTitle: scenario.title
                )
                mistakes.insert(entry, at: 0)
            }

            // Record new vocabulary automatically (deduplicated by lowercased word)
            for item in response.newVocabulary {
                let normalized = item.word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !normalized.isEmpty else { continue }
                let exists = vocab.contains { $0.word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized }
                if !exists {
                    vocab.insert(
                        VocabEntry(
                            word: item.word,
                            meaningID: item.meaningID,
                            exampleSentence: item.exampleSentence,
                            scenarioTitle: scenario.title
                        ),
                        at: 0
                    )
                }
            }

            persist()
            resultResponse = response
        } catch {
            errorMessage = error.localizedDescription
            // Remove the unsent user message on error so the user can retry cleanly
            if var currentList = conversations[scenario.id] {
                currentList.removeAll { $0.id == userMsg.id }
                conversations[scenario.id] = currentList
            }
        }

        isSending = false
        return resultResponse
    }

    public func deleteMistake(id: UUID) {
        mistakes.removeAll { $0.id == id }
        persist()
    }

    public func clearAllMistakes() {
        mistakes.removeAll()
        persist()
    }

    public func deleteVocab(id: UUID) {
        vocab.removeAll { $0.id == id }
        persist()
    }

    public func clearAllVocab() {
        vocab.removeAll()
        persist()
    }

    private func ensureStarterMessage(for scenario: Scenario) {
        if conversations[scenario.id]?.isEmpty ?? true {
            conversations[scenario.id] = [
                ChatMessage(role: .assistant, text: scenario.starterMessage)
            ]
        }
    }

    private func persist() {
        let data = PersistedData(
            settings: settings,
            conversations: conversations,
            customScenarios: customScenarios,
            mistakes: mistakes,
            vocab: vocab
        )
        try? store.save(data)
    }
}
