import Foundation
import Testing
@testable import FluentMateCore

struct GeminiLiveClientTests {
    @Test func buildSetupPayloadIncludesModelAudioVoiceAndTranscription() throws {
        let payload = GeminiLiveClient.buildSetupPayload(
            model: "gemini-2.5-flash-native-audio-preview-12-2025",
            voice: .fola,
            systemInstruction: "Be a friendly tutor."
        )

        let setup = try #require(payload["setup"] as? [String: Any])
        #expect(setup["model"] as? String == "models/gemini-2.5-flash-native-audio-preview-12-2025")

        let genConfig = try #require(setup["generationConfig"] as? [String: Any])
        #expect(genConfig["responseModalities"] as? [String] == ["AUDIO"])

        let speechConfig = try #require(genConfig["speechConfig"] as? [String: Any])
        let voiceConfig = try #require(speechConfig["voiceConfig"] as? [String: Any])
        let prebuilt = try #require(voiceConfig["prebuiltVoiceConfig"] as? [String: Any])
        #expect(prebuilt["voiceName"] as? String == "Fola")
        #expect(setup["inputAudioTranscription"] != nil)
        #expect(setup["outputAudioTranscription"] != nil)
    }

    @Test func parseServerMessageHandlesAudioTranscriptInterruptAndComplete() {
        let samplePCM = Data([0x01, 0x02, 0x03, 0x04])
        let json = """
        {
          "serverContent": {
            "interrupted": true,
            "inputTranscription": { "text": "Hello" },
            "outputTranscription": { "text": "Hi there!" },
            "modelTurn": {
              "parts": [
                { "inlineData": { "mimeType": "audio/pcm;rate=24000", "data": "\(samplePCM.base64EncodedString())" } }
              ]
            },
            "turnComplete": true
          }
        }
        """

        let events = GeminiLiveClient.parseServerMessage(Data(json.utf8))
        #expect(events.contains(.interrupted))
        #expect(events.contains(.inputTranscript("Hello")))
        #expect(events.contains(.outputTranscript("Hi there!")))
        #expect(events.contains(.audioChunk(samplePCM)))
        #expect(events.contains(.turnComplete))
    }

    @Test func legacySettingsDefaultToGeminiLiveMode() throws {
        let json = #"{"level":"beginner"}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(decoded.voiceCallMode == .geminiLive)
        #expect(decoded.geminiLiveModel == "models/gemini-2.5-flash-native-audio-preview-12-2025")
    }
}
