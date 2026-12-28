import Foundation

public struct MistakeEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let originalText: String
    public let correctedText: String
    public let naturalAlternative: String?
    public let explanationID: String
    public let grammarTopic: String
    public let scenarioTitle: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        originalText: String,
        correctedText: String,
        naturalAlternative: String? = nil,
        explanationID: String,
        grammarTopic: String,
        scenarioTitle: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.originalText = originalText
        self.correctedText = correctedText
        self.naturalAlternative = naturalAlternative
        self.explanationID = explanationID
        self.grammarTopic = grammarTopic
        self.scenarioTitle = scenarioTitle
        self.createdAt = createdAt
    }
}

public struct VocabEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let word: String
    public let meaningID: String
    public let exampleSentence: String
    public let scenarioTitle: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        word: String,
        meaningID: String,
        exampleSentence: String,
        scenarioTitle: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.word = word
        self.meaningID = meaningID
        self.exampleSentence = exampleSentence
        self.scenarioTitle = scenarioTitle
        self.createdAt = createdAt
    }
}
