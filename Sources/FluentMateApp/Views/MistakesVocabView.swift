import FluentMateCore
import SwiftUI

enum LearningLogTab: String, CaseIterable, Identifiable {
    case mistakes = "Kesalahan"
    case vocabulary = "Kosakata"

    var id: String { rawValue }
}

struct MistakesVocabView: View {
    let initialTab: LearningLogTab

    @Environment(AppState.self) private var appState
    @Environment(TTSService.self) private var ttsService

    @State private var selectedTab: LearningLogTab
    @State private var searchText: String = ""
    @State private var selectedTopic: String = "Semua"

    init(initialTab: LearningLogTab) {
        self.initialTab = initialTab
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
                .opacity(0.45)

            if selectedTab == .mistakes {
                mistakesList
            } else {
                vocabList
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: initialTab) { _, newValue in
            selectedTab = newValue
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Picker("Tab", selection: $selectedTab) {
                ForEach(LearningLogTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .frame(width: 200)

            TextField("Cari...", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .frame(maxWidth: 240)

            if selectedTab == .mistakes && !availableTopics.isEmpty {
                Picker("Topik", selection: $selectedTopic) {
                    Text("Semua Topik").tag("Semua")
                    ForEach(availableTopics, id: \.self) { topic in
                        Text(topic).tag(topic)
                    }
                }
                .controlSize(.small)
                .frame(width: 150)
            }

            Spacer()

            if selectedTab == .mistakes && !appState.mistakes.isEmpty {
                Button("Hapus Semua", role: .destructive) {
                    appState.clearAllMistakes()
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
            } else if selectedTab == .vocabulary && !appState.vocab.isEmpty {
                Button("Hapus Semua", role: .destructive) {
                    appState.clearAllVocab()
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var availableTopics: [String] {
        Array(Set(appState.mistakes.map { $0.grammarTopic })).sorted()
    }

    private var filteredMistakes: [MistakeEntry] {
        appState.mistakes.filter { entry in
            let matchesTopic = (selectedTopic == "Semua") || (entry.grammarTopic == selectedTopic)
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesSearch = q.isEmpty
                || entry.originalText.lowercased().contains(q)
                || entry.correctedText.lowercased().contains(q)
                || entry.explanationID.lowercased().contains(q)
                || entry.grammarTopic.lowercased().contains(q)
            return matchesTopic && matchesSearch
        }
    }

    private var filteredVocab: [VocabEntry] {
        appState.vocab.filter { entry in
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return q.isEmpty
                || entry.word.lowercased().contains(q)
                || entry.meaningID.lowercased().contains(q)
                || entry.exampleSentence.lowercased().contains(q)
        }
    }

    private var mistakesList: some View {
        Group {
            if filteredMistakes.isEmpty {
                ContentUnavailableView(
                    "Belum Ada Catatan Kesalahan",
                    systemImage: "checkmark.circle",
                    description: Text("Setiap koreksi dari percakapan akan tersimpan otomatis di sini.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredMistakes) { entry in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Text(entry.grammarTopic)
                                        .font(.caption2)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.secondary)
                                    Text("· \(entry.scenarioTitle)")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Spacer()
                                    Button {
                                        appState.deleteMistake(id: entry.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.borderless)
                                }

                                Text(entry.originalText)
                                    .font(.callout)
                                    .strikethrough()
                                    .foregroundStyle(.secondary)

                                Text(entry.correctedText)
                                    .font(.body)
                                    .fontWeight(.medium)
                                    .textSelection(.enabled)

                                Text(entry.explanationID)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineSpacing(2)
                                    .textSelection(.enabled)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color.secondary.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(24)
                }
            }
        }
    }

    private var vocabList: some View {
        Group {
            if filteredVocab.isEmpty {
                ContentUnavailableView(
                    "Belum Ada Kosakata Baru",
                    systemImage: "book",
                    description: Text("Kosakata baru dari percakapan akan tersimpan otomatis di sini.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredVocab) { entry in
                            HStack(alignment: .top, spacing: 12) {
                                Button {
                                    ttsService.speak(
                                        entry.word,
                                        rate: appState.settings.effectiveSpeechRate,
                                        voiceIdentifier: appState.settings.voiceIdentifier
                                    )
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 30, height: 30)
                                        .background(Color.secondary.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .help("Dengarkan pengucapan")

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text(entry.word)
                                            .font(.body)
                                            .fontWeight(.semibold)
                                        Text(entry.meaningID)
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text("\"\(entry.exampleSentence)\"")
                                        .font(.caption)
                                        .italic()
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }

                                Spacer()

                                Button {
                                    appState.deleteVocab(id: entry.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color.secondary.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(24)
                }
            }
        }
    }
}
