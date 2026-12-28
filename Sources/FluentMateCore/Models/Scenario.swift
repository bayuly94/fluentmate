import Foundation

public struct Scenario: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitleID: String
    public let systemImage: String
    public let aiRole: String
    public let starterMessage: String
    public let isCustom: Bool

    public init(
        id: String,
        title: String,
        subtitleID: String,
        systemImage: String,
        aiRole: String,
        starterMessage: String,
        isCustom: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitleID = subtitleID
        self.systemImage = systemImage
        self.aiRole = aiRole
        self.starterMessage = starterMessage
        self.isCustom = isCustom
    }

    public static let dailyConversation = Scenario(
        id: "daily-conversation",
        title: "Daily Conversation",
        subtitleID: "Obrolan santai sehari-hari",
        systemImage: "cup.and.saucer.fill",
        aiRole: "a friendly English-speaking friend having a casual daily conversation about routines, hobbies, food, weekend plans, and daily life",
        starterMessage: "Hey! How is your day going so far? Did you do anything interesting today?"
    )

    public static let workInterview = Scenario(
        id: "work-interview",
        title: "Work & Interview",
        subtitleID: "Meeting, presentasi, wawancara",
        systemImage: "briefcase.fill",
        aiRole: "a supportive hiring manager and workplace mentor practicing professional English for meetings, project updates, and job interviews",
        starterMessage: "Hello, thanks for joining today! Could you briefly tell me about yourself and what kind of work you enjoy doing?"
    )

    public static let travelAirport = Scenario(
        id: "travel-airport",
        title: "Travel & Airport",
        subtitleID: "Bandara, hotel, pesan makanan",
        systemImage: "airplane",
        aiRole: "a helpful airport staff member, hotel receptionist, or cafe server depending on the user's travel situation",
        starterMessage: "Welcome! I can help you check in or find your way around. Where are you traveling today?"
    )

    public static let freeTalk = Scenario(
        id: "free-talk",
        title: "Free Talk",
        subtitleID: "Ngobrol topik bebas",
        systemImage: "bubble.left.and.bubble.right.fill",
        aiRole: "an engaging, curious conversation partner who follows whatever topic the user wants to talk about",
        starterMessage: "Hi! We can talk about anything you like today — movies, tech, life, or random thoughts. What's on your mind?"
    )

    public static let presets: [Scenario] = [
        .dailyConversation,
        .workInterview,
        .travelAirport,
        .freeTalk
    ]

    public static func custom(topic: String) -> Scenario {
        let trimmed = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "Custom Topic" : trimmed
        return Scenario(
            id: "custom-\(title.lowercased().replacingOccurrences(of: " ", with: "-"))",
            title: title,
            subtitleID: "Skenario pilihan Anda",
            systemImage: "sparkles",
            aiRole: "a helpful English conversation partner roleplaying the following scenario with the user: \(title)",
            starterMessage: "Awesome! Let's practice \"\(title)\". Whenever you're ready, start the conversation or tell me how you'd like to begin!",
            isCustom: true
        )
    }
}
