import FluentMateCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @State private var showingNewScenarioSheet = false
    @State private var newScenarioTopic = ""

    var body: some View {
        @Bindable var bindableState = appState

        List(selection: $bindableState.selection) {
            Section("Latihan") {
                ForEach(appState.allScenarios) { scenario in
                    Label {
                        Text(scenario.title)
                            .font(.callout)
                    } icon: {
                        Image(systemName: scenario.systemImage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .tag(SidebarDestination.scenario(scenario.id))
                    .padding(.vertical, 2)
                    .contextMenu {
                        if scenario.isCustom {
                            Button("Hapus Skenario", role: .destructive) {
                                appState.removeCustomScenario(scenario)
                            }
                        }
                    }
                }

                Button {
                    newScenarioTopic = ""
                    showingNewScenarioSheet = true
                } label: {
                    Label("Topik Baru...", systemImage: "plus.circle")
                        .font(.callout)
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 3)
            }

            Section("Catatan") {
                Label {
                    HStack {
                        Text("Kesalahan")
                            .font(.callout)
                        Spacer()
                        if !appState.mistakes.isEmpty {
                            Text("\(appState.mistakes.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.12), in: Capsule())
                        }
                    }
                } icon: {
                    Image(systemName: "text.badge.checkmark")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .tag(SidebarDestination.mistakes)
                .padding(.vertical, 1)

                Label {
                    HStack {
                        Text("Kosakata")
                            .font(.callout)
                        Spacer()
                        if !appState.vocab.isEmpty {
                            Text("\(appState.vocab.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.12), in: Capsule())
                        }
                    }
                } icon: {
                    Image(systemName: "book")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .tag(SidebarDestination.vocabulary)
                .padding(.vertical, 1)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                    .opacity(0.35)
                HStack(spacing: 8) {
                    Circle()
                        .fill(appState.isReadyToChat ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(appState.providerStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    SettingsLink {
                        Image(systemName: "gearshape")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.borderless)
                    .help("Pengaturan (⌘,)")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.bar)
            }
        }
        .sheet(isPresented: $showingNewScenarioSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Buat Skenario Kustom")
                    .font(.headline)
                Text("Tuliskan situasi yang ingin Anda latih, misalnya: \"Memesan kopi di cafe\", \"Presentasi produk ke klien\", atau \"Ngobrol dengan teman baru\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Topik atau situasi...", text: $newScenarioTopic)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        createCustomScenario()
                    }
                HStack {
                    Spacer()
                    Button("Batal") {
                        showingNewScenarioSheet = false
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Mulai Latihan") {
                        createCustomScenario()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newScenarioTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .frame(width: 380)
        }
    }

    private func createCustomScenario() {
        let trimmed = newScenarioTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        appState.addCustomScenario(topic: trimmed)
        showingNewScenarioSheet = false
    }
}
