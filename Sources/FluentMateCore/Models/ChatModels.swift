import Foundation

public enum ProficiencyLevel: String, CaseIterable, Codable, Identifiable, Sendable {
    case beginner
    case intermediate
    case advanced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .beginner: return "Beginner"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        }
    }

    public var descriptionID: String {
        switch self {
        case .beginner: return "Kosakata sederhana, kalimat pendek, tempo bicara lambat."
        case .intermediate: return "Percakapan sehari-hari natural, koreksi grammar & frasa."
        case .advanced: return "Nuansa native, idiom, dan pilihan kata yang lebih tepat."
        }
    }

    public var defaultSpeechRate: Float {
        switch self {
        case .beginner: return 0.44
        case .intermediate: return 0.50
        case .advanced: return 0.55
        }
    }
}

public enum CorrectionStrictness: String, CaseIterable, Codable, Identifiable, Sendable {
    case gentle
    case balanced
    case detailed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gentle: return "Ringan"
        case .balanced: return "Sedang"
        case .detailed: return "Detail"
        }
    }

    public var descriptionID: String {
        switch self {
        case .gentle: return "Hanya koreksi kesalahan besar yang menghambat pemahaman."
        case .balanced: return "Koreksi grammar dan kosakata utama agar lebih natural."
        case .detailed: return "Koreksi grammar, preposisi, artikel, hingga nuansa native."
        }
    }
}

public enum MessageRole: String, Codable, Sendable {
    case user
    case assistant
}

public struct SuggestedVocab: Codable, Equatable, Hashable, Sendable {
    public let word: String
    public let meaningID: String
    public let exampleSentence: String

    public init(word: String, meaningID: String, exampleSentence: String) {
        self.word = word
        self.meaningID = meaningID
        self.exampleSentence = exampleSentence
    }
}

public struct MessageCorrection: Codable, Equatable, Sendable {
    public let hasCorrection: Bool
    public let originalText: String
    public let correctedText: String?
    public let naturalAlternative: String?
    public let explanationID: String?
    public let grammarTopic: String?

    public init(
        hasCorrection: Bool,
        originalText: String,
        correctedText: String? = nil,
        naturalAlternative: String? = nil,
        explanationID: String? = nil,
        grammarTopic: String? = nil
    ) {
        self.hasCorrection = hasCorrection
        self.originalText = originalText
        self.correctedText = correctedText
        self.naturalAlternative = naturalAlternative
        self.explanationID = explanationID
        self.grammarTopic = grammarTopic
    }
}

public struct ChatMessage: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let role: MessageRole
    public let text: String
    public let translationID: String?
    public let timestamp: Date
    public var correction: MessageCorrection?
    public var suggestedVocab: [SuggestedVocab]

    public init(
        id: UUID = UUID(),
        role: MessageRole,
        text: String,
        translationID: String? = nil,
        timestamp: Date = Date(),
        correction: MessageCorrection? = nil,
        suggestedVocab: [SuggestedVocab] = []
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.translationID = translationID
        self.timestamp = timestamp
        self.correction = correction
        self.suggestedVocab = suggestedVocab
    }
}

public struct AITurnResponse: Codable, Equatable, Sendable {
    public let reply: String
    public let replyTranslationID: String?
    public let hasCorrection: Bool
    public let correctedText: String?
    public let naturalAlternative: String?
    public let explanationID: String?
    public let grammarTopic: String?
    public let newVocabulary: [SuggestedVocab]

    public init(
        reply: String,
        replyTranslationID: String? = nil,
        hasCorrection: Bool,
        correctedText: String? = nil,
        naturalAlternative: String? = nil,
        explanationID: String? = nil,
        grammarTopic: String? = nil,
        newVocabulary: [SuggestedVocab] = []
    ) {
        self.reply = reply
        self.replyTranslationID = replyTranslationID
        self.hasCorrection = hasCorrection
        self.correctedText = correctedText
        self.naturalAlternative = naturalAlternative
        self.explanationID = explanationID
        self.grammarTopic = grammarTopic
        self.newVocabulary = newVocabulary
    }
}
