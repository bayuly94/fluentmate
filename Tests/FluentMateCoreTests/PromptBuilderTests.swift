import Foundation
import Testing
@testable import FluentMateCore

struct PromptBuilderTests {
    @Test func includesScenarioLevelAndIndonesianRule() {
        let prompt = PromptBuilder.buildSystemInstruction(
            scenario: .workInterview,
            level: .intermediate,
            strictness: .detailed
        )

        #expect(prompt.contains("Work & Interview"))
        #expect(prompt.contains("Intermediate"))
        #expect(prompt.contains("Detail"))
        #expect(prompt.contains("BAHASA INDONESIA"))
        #expect(prompt.contains("replyTranslationID"))
        #expect(prompt.contains("newVocabulary"))
    }
}
