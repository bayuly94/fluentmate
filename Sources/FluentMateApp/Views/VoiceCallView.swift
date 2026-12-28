import FluentMateCore
import SwiftUI

struct VoiceCallView: View {
    @Environment(AppState.self) private var appState
    @Environment(TTSService.self) private var ttsService
    @Environment(RealtimeVoiceController.self) private var controller
    @Environment(\.dismiss) private var dismiss

    @State private var pulsePhase: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topBar

            Spacer(minLength: 24)

            orbSection

            Spacer(minLength: 24)

            transcriptAndCorrectionSection
                .frame(maxWidth: 560)
                .padding(.horizontal, 32)

            Spacer(minLength: 24)

            bottomControls
                .padding(.bottom, 32)
        }
        .frame(minWidth: 680, minHeight: 540)
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear {
            if !controller.isCallActive {
                controller.startCall(appState: appState, ttsService: ttsService)
            }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulsePhase = true
            }
        }
        .onExitCommand {
            closeCall()
        }
    }

    private var topBar: some View {
        HStack {
            Text(appState.activeScenario.title)
                .font(.headline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                closeCall()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.75))
                    .frame(width: 30, height: 30)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help("Kembali ke chat (Esc)")
        }
        .padding(.horizontal, 28)
        .padding(.top, 22)
    }

    private var orbSection: some View {
        VStack(spacing: 22) {
            ZStack {
                // Soft outer ambient halo
                Circle()
                    .fill(orbTint.opacity(0.10))
                    .frame(width: 200, height: 200)
                    .scaleEffect(outerHaloScale)
                    .animation(.easeOut(duration: 0.14), value: controller.speechService.audioLevel)

                // Middle frosted ring
                Circle()
                    .fill(orbTint.opacity(0.18))
                    .frame(width: 146, height: 146)
                    .scaleEffect(middleRingScale)
                    .animation(.easeOut(duration: 0.12), value: controller.speechService.audioLevel)

                // Core orb button (tap to interrupt or send now)
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [orbTint.opacity(0.95), orbTint.opacity(0.70)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 102, height: 102)
                    .shadow(color: orbTint.opacity(0.28), radius: 22, x: 0, y: 10)
                    .scaleEffect(coreOrbScale)
                    .animation(.easeOut(duration: 0.12), value: controller.speechService.audioLevel)
                    .overlay {
                        Group {
                            switch controller.phase {
                            case .thinking:
                                ProgressView()
                                    .tint(.white)
                                    .controlSize(.regular)
                            case .muted:
                                Image(systemName: "mic.slash")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundStyle(.white)
                            case .speaking:
                                Image(systemName: "waveform")
                                    .font(.system(size: 30, weight: .light))
                                    .foregroundStyle(.white)
                            case .error:
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 26, weight: .light))
                                    .foregroundStyle(.white)
                            default:
                                Image(systemName: "mic")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
            }
            .contentShape(Circle())
            .onTapGesture {
                controller.handleOrbTap()
            }
            .help(orbHint)

            VStack(spacing: 4) {
                Text(controller.phase.statusLabelID)
                    .font(.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)

                Text(orbHint)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var transcriptAndCorrectionSection: some View {
        VStack(spacing: 16) {
            if let error = controller.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                // Live user transcript or latest AI reply
                if controller.phase == .listening {
                    let live = controller.speechService.transcript
                    Text(live.isEmpty ? "Mulai bicara dalam bahasa Inggris..." : live)
                        .font(.title3)
                        .fontWeight(.regular)
                        .foregroundStyle(live.isEmpty ? .tertiary : .primary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .animation(.easeOut(duration: 0.15), value: live)
                } else if !controller.lastAIReply.isEmpty {
                    Text(controller.lastAIReply)
                        .font(.title3)
                        .fontWeight(.regular)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                }

                // Clean inline correction card when AI corrected the previous sentence
                if let correction = controller.lastCorrection, correction.hasCorrection {
                    CorrectionCardView(correction: correction)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: controller.lastCorrection?.correctedText)
        .animation(.easeInOut(duration: 0.2), value: controller.phase)
    }

    private var bottomControls: some View {
        HStack(spacing: 14) {
            Button {
                controller.toggleMute()
            } label: {
                Image(systemName: controller.phase == .muted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(controller.phase == .muted ? .white : .primary)
                    .frame(width: 48, height: 48)
                    .background(
                        controller.phase == .muted ? Color.secondary.opacity(0.85) : Color.primary.opacity(0.08),
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
            .help(controller.phase == .muted ? "Aktifkan mikrofon" : "Jeda mikrofon")

            Button {
                controller.interruptOrSendNow()
            } label: {
                Image(systemName: controller.phase == .speaking ? "hand.raised.fill" : "arrow.up")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
                    .background(Color.primary.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
            .disabled(controller.phase == .thinking)
            .help(controller.phase == .speaking ? "Potong & bicara" : "Kirim sekarang")

            Button {
                closeCall()
            } label: {
                Image(systemName: "phone.down.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.red.opacity(0.88), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
            .help("Akhiri panggilan")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 18, x: 0, y: 8)
    }

    private var orbTint: Color {
        switch controller.phase {
        case .idle, .listening:
            return Color.accentColor
        case .thinking:
            return Color.orange
        case .speaking:
            return Color.teal
        case .muted:
            return Color.secondary
        case .error:
            return Color.red
        }
    }

    private var outerHaloScale: CGFloat {
        switch controller.phase {
        case .listening:
            return 0.92 + CGFloat(controller.speechService.audioLevel) * 0.42
        case .speaking:
            return pulsePhase ? 1.12 : 0.92
        case .thinking:
            return pulsePhase ? 1.05 : 0.95
        default:
            return 0.88
        }
    }

    private var middleRingScale: CGFloat {
        switch controller.phase {
        case .listening:
            return 0.94 + CGFloat(controller.speechService.audioLevel) * 0.28
        case .speaking:
            return pulsePhase ? 1.08 : 0.96
        case .thinking:
            return pulsePhase ? 1.03 : 0.97
        default:
            return 0.92
        }
    }

    private var coreOrbScale: CGFloat {
        switch controller.phase {
        case .listening:
            return 1.0 + CGFloat(controller.speechService.audioLevel) * 0.14
        case .speaking:
            return pulsePhase ? 1.04 : 0.98
        default:
            return 1.0
        }
    }

    private var orbHint: String {
        switch controller.phase {
        case .listening:
            return "Otomatis terkirim saat hening \(String(format: "%.1f", appState.settings.voiceSilenceSeconds)) dtk"
        case .speaking:
            return "Ketuk orb untuk memotong & bicara"
        case .thinking:
            return "Menyiapkan koreksi & balasan..."
        case .muted:
            return "Ketuk orb untuk melanjutkan"
        case .error:
            return "Ketuk orb untuk mencoba lagi"
        case .idle:
            return ""
        }
    }

    private func closeCall() {
        controller.endCall()
        dismiss()
    }
}
