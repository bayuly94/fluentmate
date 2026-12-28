import Foundation
import Testing
@testable import FluentMateCore

struct GeminiTTSClientTests {
    @Test func containsAllNineRequestedVoices() {
        let names = GeminiVoice.allCases.map(\.rawValue)
        #expect(names == ["Fola", "Arlo", "Cleo", "Finn", "Gero", "Lora", "Neno", "Olin", "Tari"])
    }

    @Test func wrapPCMAsWAVProducesValidRIFFHeader() {
        let pcm = Data(repeating: 0, count: 480)
        let wav = GeminiTTSClient.wrapPCMAsWAV(pcmData: pcm, sampleRate: 24000, channels: 1, bitsPerSample: 16)

        #expect(wav.count == 44 + pcm.count)
        #expect(String(data: wav.subdata(in: 0..<4), encoding: .ascii) == "RIFF")
        #expect(String(data: wav.subdata(in: 8..<12), encoding: .ascii) == "WAVE")
        #expect(String(data: wav.subdata(in: 36..<40), encoding: .ascii) == "data")
    }

    @Test func parsesSampleRateFromMimeType() {
        #expect(GeminiTTSClient.parseSampleRate(from: "audio/L16;codec=pcm;rate=24000") == 24000)
        #expect(GeminiTTSClient.parseSampleRate(from: "audio/L16;rate=16000") == 16000)
        #expect(GeminiTTSClient.parseSampleRate(from: "audio/wav") == nil)
    }

    @Test func legacySettingsDefaultToMacOSLocalAndFola() throws {
        let json = #"{"level":"beginner","geminiTTSModel":"gemini-2.5-flash-preview-tts"}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(decoded.ttsEngine == .macOSLocal)
        #expect(decoded.geminiVoice == .fola)
        #expect(decoded.geminiTTSModel == "gemini-3.8-flash-tts")
    }

    @Test func candidateModelsDeduplicatesAndIncludesFallbacks() {
        let models = GeminiTTSClient.candidateModels(preferred: "gemini-3.8-flash-tts")
        #expect(models == ["gemini-3.8-flash-tts", "gemini-3.8-flash-lite-tts", "gemini-2.5-flash-preview-tts"])

        let custom = GeminiTTSClient.candidateModels(preferred: "custom-tts-model")
        #expect(custom.first == "custom-tts-model")
        #expect(custom.contains("gemini-3.8-flash-tts"))
        #expect(custom.contains("gemini-3.8-flash-lite-tts"))
        #expect(custom.contains("gemini-2.5-flash-preview-tts"))
    }
}
