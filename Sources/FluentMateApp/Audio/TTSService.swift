import AVFoundation
import FluentMateCore
import Foundation
import Observation

@MainActor
@Observable
public final class TTSService: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    public var isSpeaking: Bool = false
    public var speakingText: String?
    public var lastStatusMessage: String?

    private let synthesizer = AVSpeechSynthesizer()
    private let geminiTTSClient = GeminiTTSClient()
    private var audioPlayer: AVAudioPlayer?
    private var completionHandler: (() -> Void)?
    private var synthTask: Task<Void, Never>?
    private var activeLocalUtteranceCount: Int = 0
    private var playbackGeneration: Int = 0

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en-") }
            .sorted { $0.name < $1.name }
    }

    /// Splits a paragraph into short natural sentences so TTS can start speaking
    /// the first sentence immediately while prefetching the next ones.
    public static func splitIntoSentences(_ text: String) -> [String] {
        SentenceSplitter.split(text)
    }

    public func speak(
        _ text: String,
        rate: Float,
        voiceIdentifier: String?,
        engine: TTSEngine = .macOSLocal,
        geminiVoice: GeminiVoice = .fola,
        geminiTTSModel: String = "gemini-3.8-flash-tts",
        apiKey: String = "",
        onFinished: (() -> Void)? = nil
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            onFinished?()
            return
        }

        stop()
        lastStatusMessage = nil
        completionHandler = onFinished
        let currentGen = playbackGeneration

        let sentences = Self.splitIntoSentences(trimmed)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        if engine == .geminiTTS && !trimmedKey.isEmpty {
            speakingText = trimmed
            isSpeaking = true
            let client = geminiTTSClient

            synthTask = Task { [weak self] in
                // Prefetch all sentences in parallel so sentence 1 plays ASAP and sentence 2+ are already ready
                let audioTasks: [Task<Result<Data, Error>, Never>] = sentences.map { sentence in
                    Task {
                        do {
                            let wav = try await client.synthesize(
                                text: sentence,
                                voice: geminiVoice,
                                model: geminiTTSModel,
                                apiKey: trimmedKey
                            )
                            return .success(wav)
                        } catch {
                            return .failure(error)
                        }
                    }
                }

                for (index, audioTask) in audioTasks.enumerated() {
                    let result = await audioTask.value
                    guard !Task.isCancelled, let self, self.playbackGeneration == currentGen else { return }

                    switch result {
                    case .success(let wavData):
                        do {
                            try await self.playAudioDataAndWait(wavData)
                        } catch {
                            self.speakLocalSentences(
                                Array(sentences[index...]),
                                rate: rate,
                                voiceIdentifier: voiceIdentifier
                            )
                            return
                        }
                    case .failure(let error):
                        self.lastStatusMessage = "Gemini TTS gagal, fallback ke suara macOS: \(error.localizedDescription)"
                        self.speakLocalSentences(
                            Array(sentences[index...]),
                            rate: rate,
                            voiceIdentifier: voiceIdentifier
                        )
                        return
                    }
                }

                guard !Task.isCancelled, let self, self.playbackGeneration == currentGen else { return }
                self.finishPlayback()
            }
            return
        }

        if engine == .geminiTTS && trimmedKey.isEmpty {
            lastStatusMessage = "API key Gemini belum diatur — menggunakan suara lokal macOS."
        }
        speakLocalSentences(sentences, rate: rate, voiceIdentifier: voiceIdentifier)
    }

    public func stop() {
        playbackGeneration += 1
        synthTask?.cancel()
        synthTask = nil
        completionHandler = nil
        activeLocalUtteranceCount = 0

        if let player = audioPlayer {
            player.stop()
            audioPlayer = nil
        }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        if let waiter = audioWaiter {
            audioWaiter = nil
            waiter.resume()
        }

        isSpeaking = false
        speakingText = nil
    }

    private var audioWaiter: CheckedContinuation<Void, Never>?

    private func playAudioDataAndWait(_ data: Data) async throws {
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.prepareToPlay()
        guard player.play() else {
            throw GeminiError.networkError("Gagal memutar audio.")
        }
        audioPlayer = player
        isSpeaking = true
        await withCheckedContinuation { continuation in
            self.audioWaiter = continuation
        }
    }

    private func speakLocalSentences(_ sentences: [String], rate: Float, voiceIdentifier: String?) {
        guard !sentences.isEmpty else {
            finishPlayback()
            return
        }
        let clampedRate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        let chosenVoice: AVSpeechSynthesisVoice? = {
            if let voiceIdentifier, let voice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) {
                return voice
            }
            return AVSpeechSynthesisVoice(language: "en-US")
        }()

        activeLocalUtteranceCount = sentences.count
        speakingText = sentences.joined(separator: " ")
        isSpeaking = true

        for sentence in sentences {
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.rate = clampedRate
            utterance.voice = chosenVoice
            synthesizer.speak(utterance)
        }
    }

    private func finishPlayback() {
        audioPlayer = nil
        isSpeaking = false
        speakingText = nil
        activeLocalUtteranceCount = 0
        let callback = completionHandler
        completionHandler = nil
        callback?()
    }

    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.audioPlayer = nil
            if let waiter = self.audioWaiter {
                self.audioWaiter = nil
                waiter.resume()
            }
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.activeLocalUtteranceCount > 1 {
                self.activeLocalUtteranceCount -= 1
                return
            }
            self.finishPlayback()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.activeLocalUtteranceCount = 0
            self.isSpeaking = false
            self.speakingText = nil
            self.completionHandler = nil
        }
    }
}
