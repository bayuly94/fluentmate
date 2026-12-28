import FluentMateCore
import SwiftUI

struct ChatView: View {
    @Environment(AppState.self) private var appState
    @Environment(TTSService.self) private var ttsService

    @State private var speechService = SpeechService()
    @State private var draftText: String = ""
    @State private var showingVoiceCall: Bool = false
    @FocusState private var isComposerFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
                .opacity(0.45)

            if !appState.isReadyToChat {
                apiKeyBanner
            }

            if let err = appState.errorMessage ?? speechService.errorMessage {
                errorBanner(err)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 20) {
                        ForEach(appState.activeMessages) { message in
                            MessageBubbleView(message: message)
                                .id(message.id)
                        }

                        if appState.isSending {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Mengetik...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .id("typing-indicator")
                        }
                    }
                    .frame(maxWidth: 740)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                }
                .onChange(of: appState.activeMessages.count) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: appState.isSending) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
            }

            composerBar
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: speechService.transcript) { _, newValue in
            if speechService.isRecording {
                draftText = newValue
            }
        }
        .sheet(isPresented: $showingVoiceCall) {
            VoiceCallView()
                .environment(appState)
                .environment(ttsService)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(appState.activeScenario.title)
                    .font(.headline)
                    .fontWeight(.semibold)
                Text(appState.activeScenario.subtitleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 2) {
                ForEach(ProficiencyLevel.allCases) { level in
                    let isSelected = (appState.settings.level == level)
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            appState.setLevel(level)
                        }
                    } label: {
                        Text(level.displayName)
                            .font(.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(Color(nsColor: .controlBackgroundColor))
                                        .shadow(color: .black.opacity(0.08), radius: 2, x: 0, y: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.secondary.opacity(0.10), in: Capsule())
            .fixedSize()
            .help("Pilih level bahasa Inggris Anda")

            Button {
                ttsService.stop()
                _ = speechService.stopRecording()
                showingVoiceCall = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "waveform")
                        .font(.caption)
                    Text("Voice")
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.12), in: Capsule())
                .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .disabled(!appState.isReadyToChat)
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .help("Mulai Realtime Voice Conversation (⌘⇧V)")

            Button {
                appState.toggleAutoSpeak()
                if !appState.settings.autoSpeak {
                    ttsService.stop()
                }
            } label: {
                Image(systemName: appState.settings.autoSpeak ? "speaker.wave.2" : "speaker.slash")
                    .font(.callout)
                    .foregroundStyle(appState.settings.autoSpeak ? Color.accentColor : Color.secondary)
                    .frame(width: 28, height: 26)
            }
            .buttonStyle(.borderless)
            .help(appState.settings.autoSpeak ? "Auto-Speak aktif" : "Auto-Speak nonaktif")

            Button {
                ttsService.stop()
                appState.resetActiveConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 26)
            }
            .buttonStyle(.borderless)
            .help("Obrolan Baru")
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 13)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var apiKeyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.orange)
            Text(
                appState.settings.provider == .agy
                    ? "File `agy` tidak ditemukan. Periksa path di Settings (⌘,)."
                    : "Masukkan API key Gemini di Settings (⌘,) untuk mulai."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer()
            SettingsLink {
                Text("Settings")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.08))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .font(.caption)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            Button {
                appState.errorMessage = nil
                speechService.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.07))
    }

    private var composerBar: some View {
        VStack(spacing: 8) {
            if speechService.isRecording {
                HStack(spacing: 6) {
                    Circle()
                        .fill(.red)
                        .frame(width: 7, height: 7)
                    Text("Mendengarkan...")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    handleMicButton()
                } label: {
                    Image(systemName: speechService.isRecording ? "stop.fill" : "mic")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(speechService.isRecording ? .white : .secondary)
                        .frame(width: 32, height: 32)
                        .background(
                            speechService.isRecording ? Color.red : Color.secondary.opacity(0.1),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .help(speechService.isRecording ? "Berhenti merekam" : "Bicara dengan mikrofon")

                TextField(
                    speechService.isRecording ? "Mendengarkan suara Anda..." : "Tulis atau bicara dalam bahasa Inggris...",
                    text: $draftText,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...5)
                .padding(.vertical, 7)
                .padding(.horizontal, 6)
                .focused($isComposerFocused)
                .onSubmit {
                    sendCurrentDraft()
                }

                Button {
                    sendCurrentDraft()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(canSend ? .white : .secondary)
                        .frame(width: 32, height: 32)
                        .background(
                            canSend ? Color.accentColor : Color.secondary.opacity(0.1),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .help("Kirim pesan (Enter)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                Color(nsColor: .controlBackgroundColor),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        speechService.isRecording ? Color.red.opacity(0.45) : Color.secondary.opacity(0.14),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.04), radius: 12, x: 0, y: 4)
            .frame(maxWidth: 740)
        }
        .padding(.horizontal, 28)
        .padding(.top, 10)
        .padding(.bottom, 20)
        .background(
            LinearGradient(
                colors: [
                    Color(nsColor: .textBackgroundColor).opacity(0.0),
                    Color(nsColor: .textBackgroundColor).opacity(0.95),
                    Color(nsColor: .textBackgroundColor)
                ],
                startPoint: .top,
                endPoint: .center
            )
        )
    }

    private var canSend: Bool {
        !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !appState.isSending
    }

    private func handleMicButton() {
        ttsService.stop()
        speechService.toggleRecording { finalTranscript in
            draftText = finalTranscript
            if appState.settings.autoSendVoice {
                sendCurrentDraft()
            }
        }
    }

    private func sendCurrentDraft() {
        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !appState.isSending else { return }

        if speechService.isRecording {
            _ = speechService.stopRecording()
        }
        draftText = ""
        Task {
            await appState.sendMessage(text)
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        if appState.isSending {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo("typing-indicator", anchor: .bottom)
            }
        } else if let lastID = appState.activeMessages.last?.id {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(lastID, anchor: .bottom)
            }
        }
    }
}
