import FluentMateCore
import SwiftUI

struct MessageBubbleView: View {
    let message: ChatMessage

    @Environment(AppState.self) private var appState
    @Environment(TTSService.self) private var ttsService

    var body: some View {
        if message.role == .user {
            userBubble
        } else {
            assistantBubble
        }
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack {
                Spacer(minLength: 100)
                Text(message.text)
                    .font(.body)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.white)
            }

            if let correction = message.correction {
                HStack {
                    Spacer(minLength: 72)
                    CorrectionCardView(correction: correction)
                        .frame(maxWidth: 520, alignment: .trailing)
                }
            }
        }
    }

    private var assistantBubble: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.text)
                        .font(.body)
                        .lineSpacing(3)
                        .textSelection(.enabled)

                    if let translation = message.translationID,
                       !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(translation)
                            .font(.callout)
                            .italic()
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .background(
                    Color.secondary.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.10), lineWidth: 0.5)
                )

                Spacer(minLength: 72)
            }

            HStack(spacing: 10) {
                Button {
                    if ttsService.isSpeaking && ttsService.speakingText == message.text {
                        ttsService.stop()
                    } else {
                        ttsService.speak(
                            message.text,
                            rate: appState.settings.effectiveSpeechRate,
                            voiceIdentifier: appState.settings.voiceIdentifier,
                            engine: appState.settings.ttsEngine,
                            geminiVoice: appState.settings.geminiVoice,
                            geminiTTSModel: appState.settings.geminiTTSModel,
                            apiKey: appState.loadAPIKey()
                        )
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: (ttsService.isSpeaking && ttsService.speakingText == message.text) ? "stop.fill" : "speaker.wave.2")
                            .font(.system(size: 10))
                        Text((ttsService.isSpeaking && ttsService.speakingText == message.text) ? "Stop" : "Putar")
                            .font(.caption2)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Putar suara")
            }
            .padding(.leading, 4)

            if !message.suggestedVocab.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(message.suggestedVocab, id: \.word) { vocab in
                            Button {
                                ttsService.speak(
                                    vocab.word,
                                    rate: appState.settings.effectiveSpeechRate,
                                    voiceIdentifier: appState.settings.voiceIdentifier,
                                    engine: appState.settings.ttsEngine,
                                    geminiVoice: appState.settings.geminiVoice,
                                    geminiTTSModel: appState.settings.geminiTTSModel,
                                    apiKey: appState.loadAPIKey()
                                )
                            } label: {
                                HStack(spacing: 4) {
                                    Text(vocab.word)
                                        .font(.caption)
                                        .fontWeight(.medium)
                                    Text("· \(vocab.meaningID)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.secondary.opacity(0.06), in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.secondary.opacity(0.12), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("Klik untuk mendengar: \"\(vocab.exampleSentence)\"")
                        }
                    }
                }
                .padding(.leading, 4)
            }
        }
    }
}
