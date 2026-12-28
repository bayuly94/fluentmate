import Foundation
import Testing
@testable import FluentMateCore

struct SentenceSplitterAndSettingsTests {
    @Test func splitsMultipleSentencesCleanly() {
        let parts = SentenceSplitter.split("Hello there! How was your day? I went home.")
        #expect(parts == ["Hello there!", "How was your day?", "I went home."])
    }

    @Test func handlesEmptyAndTrailingText() {
        #expect(SentenceSplitter.split("   ") == [])
        #expect(SentenceSplitter.split("No punctuation here") == ["No punctuation here"])
    }

    @Test func liveActivityWidthValuesAreOrdered() {
        #expect(LiveActivityWidth.compact.points < LiveActivityWidth.medium.points)
        #expect(LiveActivityWidth.medium.points < LiveActivityWidth.wide.points)
    }

    @Test func ttsCacheKeyNormalizesWhitespace() {
        let a = GeminiTTSClient.cacheKey(model: "gemini-3.8-flash-tts", voice: .fola, text: "Hello!")
        let b = GeminiTTSClient.cacheKey(model: "gemini-3.8-flash-tts", voice: .fola, text: "  Hello!  ")
        #expect(a == b)
    }
}
