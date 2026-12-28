import AVFoundation
import Foundation
import Observation
import Speech

@MainActor
@Observable
public final class SpeechService {
    public var isRecording: Bool = false
    public var transcript: String = ""
    public var audioLevel: Float = 0.0
    public var errorMessage: String?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    private var silenceTask: Task<Void, Never>?
    private var silenceTimeoutSeconds: Double?
    private var onSilenceDetected: ((String) -> Void)?
    private var hasDetectedSpeech: Bool = false
    private var lastTranscriptWasFinal: Bool = false
    private var lastTranscriptEndedSentence: Bool = false

    public init() {}

    public func toggleRecording(onFinalTranscript: ((String) -> Void)? = nil) {
        if isRecording {
            let final = stopRecording()
            if !final.isEmpty {
                onFinalTranscript?(final)
            }
        } else {
            Task {
                await startRecording()
            }
        }
    }

    /// Starts speech recognition. When `autoEndSilenceSeconds` is provided, automatically
    /// finishes the turn after the user stays silent for that duration once speech has started.
    public func startRecording(
        autoEndSilenceSeconds: Double? = nil,
        onSilenceEnded: ((String) -> Void)? = nil
    ) async {
        errorMessage = nil
        silenceTimeoutSeconds = autoEndSilenceSeconds
        onSilenceDetected = onSilenceEnded
        hasDetectedSpeech = false
        lastTranscriptWasFinal = false
        lastTranscriptEndedSentence = false
        cancelSilenceTimer()

        let speechAllowed = await requestSpeechAuthorization()
        guard speechAllowed else {
            errorMessage = "Izin Speech Recognition ditolak. Aktifkan di System Settings → Privacy & Security → Speech Recognition."
            return
        }

        let micAllowed = await requestMicAuthorization()
        guard micAllowed else {
            errorMessage = "Izin Mikrofon ditolak. Aktifkan di System Settings → Privacy & Security → Microphone."
            return
        }

        guard let speechRecognizer, speechRecognizer.isAvailable else {
            errorMessage = "Layanan pengenalan suara sedang tidak tersedia."
            return
        }

        cancelExistingTask()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if speechRecognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        // Enable built-in acoustic echo cancellation when available
        try? inputNode.setVoiceProcessingEnabled(true)
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.recognitionRequest?.append(buffer)

            let level = Self.computeNormalizedRMS(buffer: buffer)
            Task { @MainActor in
                self.audioLevel = (self.audioLevel * 0.60) + (level * 0.40)
                // Light noise gate prevents fan/ambient hum from perpetually extending silence timeout
                if level > 0.20 && self.hasDetectedSpeech {
                    self.resetSilenceTimerIfNeeded()
                }
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            errorMessage = "Gagal memulai mikrofon: \(error.localizedDescription)"
            cleanupAudio()
            return
        }

        isRecording = true
        transcript = ""

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.lastTranscriptWasFinal = result.isFinal
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.lastTranscriptEndedSentence = trimmed.hasSuffix(".") || trimmed.hasSuffix("?") || trimmed.hasSuffix("!")
                    if text != self.transcript {
                        self.transcript = text
                        if !trimmed.isEmpty {
                            self.hasDetectedSpeech = true
                            self.resetSilenceTimerIfNeeded()
                        }
                    } else if result.isFinal && self.hasDetectedSpeech {
                        self.resetSilenceTimerIfNeeded()
                    }
                }
                if let error {
                    if self.isRecording {
                        self.errorMessage = "Pengenalan suara berhenti: \(error.localizedDescription)"
                        _ = self.stopRecording()
                    }
                }
            }
        }
    }

    @discardableResult
    public func stopRecording() -> String {
        let finalText = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        isRecording = false
        audioLevel = 0.0
        hasDetectedSpeech = false
        cancelSilenceTimer()
        onSilenceDetected = nil
        silenceTimeoutSeconds = nil
        cleanupAudio()
        return finalText
    }

    private func resetSilenceTimerIfNeeded() {
        guard isRecording, let baseTimeout = silenceTimeoutSeconds, baseTimeout > 0 else { return }
        // Adaptive endpointing: wrap up briskly when Speech marks final or sentence punctuation
        let effectiveTimeout: Double
        if lastTranscriptWasFinal {
            effectiveTimeout = min(baseTimeout, 0.55)
        } else if lastTranscriptEndedSentence {
            effectiveTimeout = min(baseTimeout, 0.85)
        } else {
            effectiveTimeout = baseTimeout
        }
        cancelSilenceTimer()
        silenceTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(Int(effectiveTimeout * 1000)))
            } catch {
                return
            }
            guard let self, self.isRecording else { return }
            let finalText = self.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !finalText.isEmpty else { return }
            let callback = self.onSilenceDetected
            _ = self.stopRecording()
            callback?(finalText)
        }
    }

    private func cancelSilenceTimer() {
        silenceTask?.cancel()
        silenceTask = nil
    }

    private func cleanupAudio() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private func cancelExistingTask() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
    }

    private func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    private func requestMicAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private static func computeNormalizedRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0.0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0.0 }

        var sum: Float = 0.0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        // Scale typical voice RMS (~0.01–0.2) into 0...1
        return min(max(rms * 6.5, 0.0), 1.0)
    }
}
