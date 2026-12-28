import AVFoundation
import Foundation
import Observation

/// Unified full-duplex audio engine for Gemini Live API:
/// - Streams 16kHz mono Int16 PCM microphone input with hardware/software echo cancellation.
/// - Plays 24kHz mono Int16 PCM audio chunks gaplessly with instant barge-in flushing.
@MainActor
@Observable
public final class LiveAudioEngine {
    public var audioLevel: Float = 0.0
    public var isRunning: Bool = false

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var micConverter: AVAudioConverter?
    private let targetInputFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16,
        sampleRate: 16000,
        channels: 1,
        interleaved: true
    )!
    private let playbackFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 24000,
        channels: 1,
        interleaved: false
    )!

    private var onPCMChunk: ((Data) -> Void)?
    private var isPlayerAttached: Bool = false
    private var isMuted: Bool = false

    public init() {}

    public func start(onPCMChunk: @escaping (Data) -> Void) async throws {
        let allowed = await requestMicAuthorization()
        guard allowed else {
            throw NSError(
                domain: "LiveAudioEngine",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Izin Mikrofon ditolak. Aktifkan di System Settings → Privacy & Security → Microphone."]
            )
        }

        stop()
        self.onPCMChunk = onPCMChunk

        let inputNode = engine.inputNode
        try? inputNode.setVoiceProcessingEnabled(true)

        if !isPlayerAttached {
            engine.attach(playerNode)
            engine.connect(playerNode, to: engine.mainMixerNode, format: playbackFormat)
            isPlayerAttached = true
        }

        let hwInputFormat = inputNode.outputFormat(forBus: 0)
        micConverter = AVAudioConverter(from: hwInputFormat, to: targetInputFormat)

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1600, format: hwInputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let level = Self.computeRMS(buffer: buffer)
            Task { @MainActor in
                self.audioLevel = (self.audioLevel * 0.55) + (level * 0.45)
            }
            self.processMicBuffer(buffer)
        }

        engine.prepare()
        try engine.start()
        playerNode.play()
        isRunning = true
    }

    public func setMuted(_ muted: Bool) {
        isMuted = muted
        if muted {
            audioLevel = 0
        }
    }

    public func enqueuePCM24k(_ pcmData: Data) {
        guard isRunning, !pcmData.isEmpty else { return }
        let sampleCount = pcmData.count / MemoryLayout<Int16>.size
        guard sampleCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: AVAudioFrameCount(sampleCount)),
              let channel = buffer.floatChannelData?[0] else {
            return
        }
        buffer.frameLength = AVAudioFrameCount(sampleCount)

        pcmData.withUnsafeBytes { rawBuffer in
            let int16Ptr = rawBuffer.bindMemory(to: Int16.self)
            for i in 0..<sampleCount {
                channel[i] = Float(Int16(littleEndian: int16Ptr[i])) / 32768.0
            }
        }

        if !playerNode.isPlaying {
            playerNode.play()
        }
        playerNode.scheduleBuffer(buffer, completionHandler: nil)
    }

    public func interruptPlayback() {
        guard isPlayerAttached else { return }
        playerNode.stop()
        if isRunning {
            playerNode.play()
        }
    }

    public func stop() {
        isRunning = false
        audioLevel = 0
        onPCMChunk = nil
        if engine.isRunning {
            engine.stop()
        }
        engine.inputNode.removeTap(onBus: 0)
        if isPlayerAttached {
            playerNode.stop()
        }
        micConverter = nil
    }

    private func processMicBuffer(_ inputBuffer: AVAudioPCMBuffer) {
        guard !isMuted, let converter = micConverter, let callback = onPCMChunk else { return }

        let ratio = targetInputFormat.sampleRate / inputBuffer.format.sampleRate
        let outCapacity = AVAudioFrameCount(Double(inputBuffer.frameLength) * ratio) + 16
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetInputFormat, frameCapacity: outCapacity) else {
            return
        }

        var error: NSError?
        var provided = false
        let status = converter.convert(to: outputBuffer, error: &error) { _, outStatus in
            if provided {
                outStatus.pointee = .noDataNow
                return nil
            }
            provided = true
            outStatus.pointee = .haveData
            return inputBuffer
        }

        guard status != .error, error == nil, outputBuffer.frameLength > 0,
              let int16Channel = outputBuffer.int16ChannelData?[0] else {
            return
        }

        let byteCount = Int(outputBuffer.frameLength) * MemoryLayout<Int16>.size
        let data = Data(bytes: int16Channel, count: byteCount)
        callback(data)
    }

    private func requestMicAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private static func computeRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0.0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0.0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let s = channelData[i]
            sum += s * s
        }
        let rms = sqrt(sum / Float(frameLength))
        return min(max(rms * 6.5, 0.0), 1.0)
    }
}
