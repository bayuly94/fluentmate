import AppKit
import FluentMateCore
import SwiftUI

private struct OverlayHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct NotchLiveActivityView: View {
    @Environment(AppState.self) private var appState
    @Environment(RealtimeVoiceController.self) private var voiceController
    @Environment(TTSService.self) private var ttsService
    @Environment(NotchOverlayController.self) private var notchController

    let onOpenApp: () -> Void
    let onDismiss: () -> Void

    @State private var wavePhase: Bool = false

    private var isExpanded: Bool {
        notchController.mode == .expanded
    }

    private var statusColor: Color {
        if voiceController.isCallActive {
            switch voiceController.phase {
            case .listening: return .cyan
            case .thinking: return .orange
            case .speaking: return .green
            case .muted: return .gray
            case .error: return .red
            case .idle: return .secondary
            }
        }
        return ttsService.isSpeaking ? .green : .secondary
    }

    private var statusLabel: String {
        if voiceController.isCallActive {
            switch voiceController.phase {
            case .listening: return "Listening..."
            case .thinking: return "Thinking..."
            case .speaking: return "Speaking..."
            case .muted: return "Muted"
            case .error: return "Error"
            case .idle: return "Ready"
            }
        }
        return ttsService.isSpeaking ? "Speaking..." : "FluentMate"
    }

    private var aiReplyEN: String {
        if voiceController.isCallActive {
            return voiceController.lastAIReply.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return notchController.standaloneSubtitleEN.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var aiReplyID: String? {
        guard appState.settings.showTranslationInNotch else { return nil }
        let raw = voiceController.isCallActive
            ? voiceController.lastAIReplyTranslationID
            : notchController.standaloneSubtitleID
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }

    private var userSpeechText: String {
        guard voiceController.isCallActive else { return "" }
        let live = voiceController.speechService.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !live.isEmpty { return live }
        return voiceController.liveUserText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow

            if isExpanded {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 0.75)
                    .padding(.horizontal, 14)

                expandedContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            GeometryReader { geo in
                Color.clear
                    .preference(key: OverlayHeightPreferenceKey.self, value: geo.size.height)
            }
        }
        .onPreferenceChange(OverlayHeightPreferenceKey.self) { height in
            if height > 0 {
                notchController.updateContentHeight(height)
            }
        }
        .background {
            ZStack {
                OverlayGlassBackground()
                Color.black.opacity(0.28)
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.11),
                        Color.clear,
                        Color.black.opacity(0.12)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .clipShape(cardShape)
        }
        .overlay(
            cardShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.30),
                            Color.white.opacity(0.09)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        )
        .onHover { hovering in
            notchController.setHovering(hovering, isCallActive: voiceController.isCallActive)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                wavePhase = true
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.38))
                    .frame(width: 20, height: 20)
                    .blur(radius: 3.5)
                    .scaleEffect(wavePhase ? 1.20 : 0.86)
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
            }

            Text(statusLabel)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 2.5) {
                ForEach(0..<5, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(statusColor.opacity(0.95))
                        .frame(width: 2.5, height: barHeight(index: index))
                        .animation(.easeOut(duration: 0.08), value: voiceController.activeAudioLevel)
                        .animation(
                            .easeInOut(duration: 0.35).delay(Double(index) * 0.06),
                            value: wavePhase
                        )
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var recentConversationTurns: [ChatMessage] {
        guard voiceController.isCallActive else { return [] }
        return Array(appState.activeMessages.suffix(3))
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let ttsNotice = ttsService.lastStatusMessage, !ttsNotice.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                    Text(ttsNotice)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        ttsService.lastStatusMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if voiceController.isCallActive && !recentConversationTurns.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(recentConversationTurns) { msg in
                        if msg.role == .assistant {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(msg.text)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineSpacing(1.5)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if appState.settings.showTranslationInNotch,
                                       let translation = msg.translationID,
                                       !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Text(translation)
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color(red: 0.74, green: 0.84, blue: 1.0))
                                            .italic()
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Spacer(minLength: 18)
                            }
                        } else {
                            HStack {
                                Spacer(minLength: 28)
                                Text(msg.text)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.95))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.cyan.opacity(0.26), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }

                    let liveDraft = voiceController.speechService.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !liveDraft.isEmpty && liveDraft != recentConversationTurns.last?.text {
                        HStack {
                            Spacer(minLength: 28)
                            Text(liveDraft)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.92))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.cyan.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
            } else {
                if !aiReplyEN.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(aiReplyEN)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)

                            if let translation = aiReplyID {
                                Text(translation)
                                    .font(.system(size: 11.5, weight: .regular))
                                    .foregroundStyle(Color(red: 0.74, green: 0.84, blue: 1.0))
                                    .italic()
                                    .lineSpacing(1.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Spacer(minLength: 18)
                    }
                }

                if !userSpeechText.isEmpty {
                    HStack {
                        Spacer(minLength: 28)
                        Text(userSpeechText)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.95))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.cyan.opacity(0.26), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            if voiceController.isCallActive,
               let correction = voiceController.lastCorrection,
               correction.hasCorrection,
               let corrected = correction.correctedText,
               !corrected.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.yellow)
                    Text(corrected)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.84))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 1)
            }

            HStack(spacing: 8) {
                if voiceController.isCallActive {
                    Button {
                        voiceController.toggleMute()
                    } label: {
                        Image(systemName: voiceController.phase == .muted ? "mic.fill" : "mic.slash.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(OverlayIconCircleStyle(tint: voiceController.phase == .muted ? .cyan.opacity(0.85) : .white.opacity(0.16)))
                    .help(voiceController.phase == .muted ? "Lanjutkan mikrofon" : "Mute mikrofon")

                    Button {
                        voiceController.interruptOrSendNow()
                    } label: {
                        Image(systemName: voiceController.phase == .speaking ? "hand.raised.fill" : "arrow.up")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(OverlayIconCircleStyle(tint: .white.opacity(0.16)))
                    .disabled(voiceController.phase == .thinking)
                    .help(voiceController.phase == .speaking ? "Potong & bicara" : "Kirim sekarang")
                }

                Button {
                    onOpenApp()
                } label: {
                    Image(systemName: "macwindow")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(OverlayIconCircleStyle(tint: .white.opacity(0.14)))
                .help("Buka FluentMate")

                Spacer()

                if voiceController.isCallActive {
                    Button {
                        voiceController.endCall()
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(OverlayIconCircleStyle(tint: .red.opacity(0.86)))
                    .help("Akhiri panggilan")
                } else {
                    Button {
                        ttsService.stop()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(OverlayIconCircleStyle(tint: .white.opacity(0.14)))
                    .help("Tutup")
                }
            }
            .padding(.top, 5)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func barHeight(index: Int) -> CGFloat {
        // Symmetrical multipliers so the center bar peaks tallest like a real voice meter
        let weights: [CGFloat] = [0.50, 0.80, 1.00, 0.80, 0.50]
        let w = weights[index % weights.count]

        if voiceController.isCallActive && voiceController.phase == .listening {
            let level = CGFloat(min(max(voiceController.activeAudioLevel, 0.0), 1.0))
            // Calm 3.5pt idle bar that rises smoothly up to 18pt strictly with real mic input
            return 3.5 + (level * 14.5 * w)
        }

        if voiceController.phase == .speaking || ttsService.isSpeaking {
            let base: [CGFloat] = wavePhase ? [6, 12, 16, 10, 5] : [11, 7, 13, 15, 8]
            return base[index % base.count]
        }

        if voiceController.phase == .thinking {
            let pulse: [CGFloat] = wavePhase ? [4, 6, 8, 6, 4] : [6, 8, 4, 8, 6]
            return pulse[index % pulse.count]
        }

        return 3.5
    }
}

private struct OverlayGlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .hudWindow
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: .darkAqua)
    }
}

private struct OverlayIconCircleStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(tint.opacity(configuration.isPressed ? 0.65 : 1.0), in: Circle())
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
