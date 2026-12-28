import FluentMateCore
import Foundation
import Observation

public enum VoiceCallPhase: Equatable {
    case idle
    case listening
    case thinking
    case speaking
    case muted
    case error(String)

    public var statusLabelID: String {
        switch self {
        case .idle: return "Siap"
        case .listening: return "Listening..."
        case .thinking: return "Thinking..."
        case .speaking: return "Speaking..."
        case .muted: return "Muted"
        case .error: return "Error"
        }
    }
}

@MainActor
@Observable
public final class RealtimeVoiceController {
    public var phase: VoiceCallPhase = .idle
    public var liveUserText: String = ""
    public var lastAIReply: String = ""
    public var lastAIReplyTranslationID: String?
    public var lastCorrection: MessageCorrection?
    public var errorMessage: String?

    public let speechService = SpeechService()
    public let liveAudioEngine = LiveAudioEngine()
    private let geminiLiveClient = GeminiLiveClient()
    private var liveEventTask: Task<Void, Never>?
    private var isUsingLiveWebSocket: Bool = false
    private var liveOutputBuffer: String = ""

    public private(set) var isCallActive: Bool = false
    private weak var appState: AppState?
    private weak var ttsService: TTSService?

    public var activeAudioLevel: Float {
        isUsingLiveWebSocket ? liveAudioEngine.audioLevel : speechService.audioLevel
    }

    public var activeSubtitleEN: String {
        switch phase {
        case .listening:
            let live = isUsingLiveWebSocket ? liveUserText : speechService.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            return live.isEmpty ? liveUserText : live
        case .thinking:
            return liveUserText
        case .speaking, .muted, .idle:
            return lastAIReply
        case .error(let message):
            return message
        }
    }

    public var activeSubtitleID: String? {
        switch phase {
        case .speaking, .muted, .idle:
            return lastAIReplyTranslationID
        case .listening, .thinking, .error:
            return nil
        }
    }

    public init() {}

    public func startCall(appState: AppState, ttsService: TTSService) {
        guard !isCallActive else { return }
        self.appState = appState
        self.ttsService = ttsService
        self.isCallActive = true
        self.errorMessage = nil
        self.liveUserText = ""
        self.liveOutputBuffer = ""
        self.lastCorrection = nil
        let lastAssistant = appState.activeMessages.last(where: { $0.role == .assistant })
        self.lastAIReply = lastAssistant?.text ?? ""
        self.lastAIReplyTranslationID = lastAssistant?.translationID

        let apiKey = appState.loadAPIKey().trimmingCharacters(in: .whitespacesAndNewlines)
        if appState.settings.voiceCallMode == .geminiLive && !apiKey.isEmpty {
            startGeminiLiveSession(appState: appState, apiKey: apiKey)
        } else {
            isUsingLiveWebSocket = false
            appState.warmupVoiceSession()
            beginListening()
        }
    }

    public func endCall() {
        isCallActive = false
        phase = .idle
        liveUserText = ""
        liveOutputBuffer = ""
        errorMessage = nil
        if isUsingLiveWebSocket {
            isUsingLiveWebSocket = false
            liveEventTask?.cancel()
            liveEventTask = nil
            liveAudioEngine.stop()
            let client = geminiLiveClient
            Task { await client.disconnect() }
        } else {
            _ = speechService.stopRecording()
            ttsService?.stop()
            appState?.stopVoiceSession()
        }
    }

    public func toggleMute() {
        guard isCallActive else { return }
        if isUsingLiveWebSocket {
            if phase == .muted {
                liveAudioEngine.setMuted(false)
                phase = .listening
            } else {
                liveAudioEngine.setMuted(true)
                phase = .muted
            }
            return
        }

        if phase == .muted {
            beginListening()
        } else {
            _ = speechService.stopRecording()
            ttsService?.stop()
            phase = .muted
        }
    }

    public func interruptOrSendNow() {
        guard isCallActive else { return }
        if isUsingLiveWebSocket {
            liveAudioEngine.interruptPlayback()
            phase = .listening
            return
        }

        switch phase {
        case .speaking:
            ttsService?.stop()
            beginListening()
        case .listening:
            let text = speechService.stopRecording()
            if !text.isEmpty {
                Task { await handleCompletedSpeech(text) }
            }
        case .muted:
            beginListening()
        case .error:
            errorMessage = nil
            beginListening()
        default:
            break
        }
    }

    public func handleOrbTap() {
        interruptOrSendNow()
    }

    // MARK: - Full-Duplex Gemini Live WebSocket Mode

    private func startGeminiLiveSession(appState: AppState, apiKey: String) {
        isUsingLiveWebSocket = true
        phase = .thinking

        let instruction = """
        You are FluentMate, a warm, natural English conversation partner for an Indonesian learner.
        Scenario: \(appState.activeScenario.title). Role: \(appState.activeScenario.aiRole).
        Level: \(appState.settings.level.displayName).
        Speak naturally in concise conversational English (1-2 sentences), like a real live phone call.
        When the user makes a clear grammar mistake, briefly give the natural phrasing in a friendly way.
        """

        let liveModel = appState.settings.geminiLiveModel
        let liveVoice = appState.settings.geminiVoice
        let client = geminiLiveClient

        liveEventTask = Task { [weak self] in
            let stream = await client.connect(
                apiKey: apiKey,
                model: liveModel,
                voice: liveVoice,
                systemInstruction: instruction
            )

            for await event in stream {
                guard !Task.isCancelled, let self, self.isCallActive else { break }
                await self.handleLiveEvent(event, appState: appState)
            }
        }
    }

    private func handleLiveEvent(_ event: GeminiLiveEvent, appState: AppState) async {
        switch event {
        case .connected:
            do {
                let client = geminiLiveClient
                try await liveAudioEngine.start { pcmChunk in
                    Task {
                        await client.sendAudioChunk(pcmChunk)
                    }
                }
                phase = .listening
            } catch {
                // Fall back smoothly to turn-based mode if mic/audio engine fails
                fallbackToTurnBased(appState: appState, reason: error.localizedDescription)
            }

        case .audioChunk(let pcm24k):
            phase = .speaking
            liveAudioEngine.enqueuePCM24k(pcm24k)

        case .inputTranscript(let text):
            liveUserText = (liveUserText + text).trimmingCharacters(in: .whitespacesAndNewlines)

        case .outputTranscript(let text):
            liveOutputBuffer += text
            lastAIReply = liveOutputBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            lastAIReplyTranslationID = nil

        case .interrupted:
            liveAudioEngine.interruptPlayback()
            liveOutputBuffer = ""
            phase = .listening

        case .turnComplete:
            if !liveOutputBuffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lastAIReply = liveOutputBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            liveOutputBuffer = ""
            liveUserText = ""
            phase = .listening

        case .error(let msg):
            if !liveAudioEngine.isRunning {
                fallbackToTurnBased(appState: appState, reason: msg)
            } else {
                errorMessage = msg
                phase = .error(msg)
            }

        case .disconnected:
            if isCallActive && isUsingLiveWebSocket {
                fallbackToTurnBased(appState: appState, reason: nil)
            }
        }
    }

    private func fallbackToTurnBased(appState: AppState, reason: String?) {
        isUsingLiveWebSocket = false
        liveEventTask?.cancel()
        liveEventTask = nil
        liveAudioEngine.stop()
        if let reason, !reason.isEmpty {
            errorMessage = "Live API beralih ke mode standar: \(reason)"
        }
        appState.warmupVoiceSession()
        beginListening()
    }

    // MARK: - Turn-Based (`agy` CLI) Mode

    private func beginListening() {
        guard isCallActive, let appState else { return }
        ttsService?.stop()
        phase = .listening
        liveUserText = ""
        errorMessage = nil

        let silenceSeconds = max(0.7, min(appState.settings.voiceSilenceSeconds, 2.5))
        Task { [weak self] in
            guard let self else { return }
            await self.speechService.startRecording(autoEndSilenceSeconds: silenceSeconds) { [weak self] finalText in
                guard let self, self.isCallActive else { return }
                Task { @MainActor in
                    await self.handleCompletedSpeech(finalText)
                }
            }
            if let err = self.speechService.errorMessage, self.isCallActive {
                self.errorMessage = err
                self.phase = .error(err)
            }
        }
    }

    private func handleCompletedSpeech(_ rawText: String) async {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isCallActive, !text.isEmpty, let appState, let ttsService else {
            if isCallActive { beginListening() }
            return
        }

        liveUserText = text
        phase = .thinking
        errorMessage = nil

        guard let response = await appState.sendVoiceTurn(text) else {
            let err = appState.errorMessage ?? "Tidak mendapat balasan dari AI."
            errorMessage = err
            phase = .error(err)
            return
        }

        guard isCallActive else { return }

        lastAIReply = response.reply
        lastAIReplyTranslationID = response.replyTranslationID
        if response.hasCorrection {
            lastCorrection = MessageCorrection(
                hasCorrection: true,
                originalText: text,
                correctedText: response.correctedText,
                naturalAlternative: response.naturalAlternative,
                explanationID: response.explanationID,
                grammarTopic: response.grammarTopic
            )
        } else {
            lastCorrection = nil
        }

        var spokenParts: [String] = []
        if appState.settings.speakCorrectionInVoice,
           response.hasCorrection,
           let corrected = response.correctedText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !corrected.isEmpty {
            spokenParts.append("You can say: \(corrected).")
        }
        spokenParts.append(response.reply)
        let spokenText = spokenParts.joined(separator: " ")

        phase = .speaking
        ttsService.speak(
            spokenText,
            rate: appState.settings.effectiveSpeechRate,
            voiceIdentifier: appState.settings.voiceIdentifier,
            engine: appState.settings.ttsEngine,
            geminiVoice: appState.settings.geminiVoice,
            geminiTTSModel: appState.settings.geminiTTSModel,
            apiKey: appState.loadAPIKey()
        ) { [weak self] in
            guard let self, self.isCallActive, self.phase == .speaking else { return }
            self.beginListening()
        }
    }
}
