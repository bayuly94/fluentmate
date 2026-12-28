import Foundation

public struct PersistedData: Codable, Equatable, Sendable {
    public var settings: AppSettings
    public var conversations: [String: [ChatMessage]]
    public var customScenarios: [Scenario]
    public var mistakes: [MistakeEntry]
    public var vocab: [VocabEntry]

    public init(
        settings: AppSettings = AppSettings(),
        conversations: [String: [ChatMessage]] = [:],
        customScenarios: [Scenario] = [],
        mistakes: [MistakeEntry] = [],
        vocab: [VocabEntry] = []
    ) {
        self.settings = settings
        self.conversations = conversations
        self.customScenarios = customScenarios
        self.mistakes = mistakes
        self.vocab = vocab
    }
}

public protocol LocalStoring: Sendable {
    func load() -> PersistedData
    func save(_ data: PersistedData) throws
}

public final class LocalStore: LocalStoring, Sendable {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.fileURL = appSupport
                .appendingPathComponent("FluentMate", isDirectory: true)
                .appendingPathComponent("data.json")
        }
    }

    public func load() -> PersistedData {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return PersistedData()
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(PersistedData.self, from: data)
        } catch {
            return PersistedData()
        }
    }

    public func save(_ data: PersistedData) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(data)
        try encoded.write(to: fileURL, options: [.atomic])
    }
}
