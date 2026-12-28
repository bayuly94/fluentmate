import AVFoundation
import FluentMateCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TTSService.self) private var ttsService

    @State private var apiKeyInput: String = ""
    @State private var saveStatus: String?
    @State private var modelStatus: String?
    @State private var isLoadingModels: Bool = false
    @State private var liveModels: [String] = []
    @State private var draftSettings: AppSettings = AppSettings()
    @State private var launchAtLogin: Bool = false
    @State private var launchAtLoginStatus: String?

    private let suggestedModels = [
        "gemini-3.8-flash",
        "gemini-3.5-flash-lite",
        "gemini-3.1-pro-preview"
    ]

    private var modelOptions: [String] {
        liveModels.isEmpty ? suggestedModels : liveModels
    }

    var body: some View {
        Form {
            Section("Backend AI") {
                Picker("Provider", selection: $draftSettings.provider) {
                    ForEach(AIProvider.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
            }

            if draftSettings.provider == .agy {
                Section("AGY CLI") {
                    TextField("Path agy", text: $draftSettings.agyPath)
                        .textFieldStyle(.roundedBorder)
                    TextField("Model (opsional, kosongkan untuk default)", text: $draftSettings.agyModel)
                        .textFieldStyle(.roundedBorder)
                    Text("Menggunakan `agy` CLI lokal secara langsung tanpa perlu API key atau `mgy`.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Google Gemini API") {
                SecureField("API Key Gemini", text: $apiKeyInput)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Simpan API Key") {
                        saveAPIKey()
                    }
                    .buttonStyle(.borderedProminent)

                    if !apiKeyInput.isEmpty {
                        Button("Hapus Key", role: .destructive) {
                            apiKeyInput = ""
                            saveAPIKey()
                        }
                    }

                    Spacer()

                    if let saveStatus {
                        Text(saveStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("API key disimpan secara aman di macOS Keychain, tidak pernah ditulis sebagai teks biasa di disk.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    TextField("Nama model", text: $draftSettings.model)
                        .textFieldStyle(.roundedBorder)
                    Menu("Pilih") {
                        ForEach(modelOptions, id: \.self) { model in
                            Button(model) {
                                draftSettings.model = model
                            }
                        }
                    }
                    .fixedSize()

                    Button {
                        fetchModels()
                    } label: {
                        if isLoadingModels {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Muat Daftar Model")
                        }
                    }
                    .disabled(isLoadingModels || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let modelStatus {
                    Text(modelStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                }
            }

            Section("Pengaturan Belajar") {
                Picker("Level Bahasa Inggris", selection: $draftSettings.level) {
                    ForEach(ProficiencyLevel.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                Text(draftSettings.level.descriptionID)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Picker("Ketelitian Koreksi", selection: $draftSettings.strictness) {
                    ForEach(CorrectionStrictness.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Text(draftSettings.strictness.descriptionID)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section("Suara & Mikrofon") {
                Toggle("Bacakan balasan AI secara otomatis (Auto-Speak)", isOn: $draftSettings.autoSpeak)
                Toggle("Kirim otomatis setelah berhenti merekam suara", isOn: $draftSettings.autoSendVoice)
                Toggle("Sebut singkat kalimat yang benar saat koreksi di Voice Call", isOn: $draftSettings.speakCorrectionInVoice)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Jeda hening otomatis (Voice Call)")
                        Spacer()
                        Text("\(String(format: "%.1f", draftSettings.voiceSilenceSeconds)) dtk")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $draftSettings.voiceSilenceSeconds, in: 0.7...2.5, step: 0.1)
                }

                Picker("Mode Voice Call", selection: $draftSettings.voiceCallMode) {
                    ForEach(VoiceCallMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if draftSettings.voiceCallMode == .geminiLive {
                    TextField("Model Gemini Live", text: $draftSettings.geminiLiveModel)
                        .textFieldStyle(.roundedBorder)
                    Text("Streaming audio dua arah (WebSocket PCM) dengan echo cancellation dan barge-in alami. Membutuhkan Gemini API Key — otomatis fallback ke AGY CLI bila key kosong.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Picker("Engine Suara (TTS)", selection: $draftSettings.ttsEngine) {
                    ForEach(TTSEngine.allCases) { engine in
                        Text(engine.displayName).tag(engine)
                    }
                }

                if draftSettings.ttsEngine == .geminiTTS {
                    Picker("Persona Suara Gemini", selection: $draftSettings.geminiVoice) {
                        ForEach(GeminiVoice.allCases) { voice in
                            Text("\(voice.rawValue) — \(voice.descriptionID)").tag(voice)
                        }
                    }

                    TextField("Model Gemini TTS", text: $draftSettings.geminiTTSModel)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        SecureField("Gemini API Key (untuk TTS)", text: $apiKeyInput)
                            .textFieldStyle(.roundedBorder)
                        Button("Simpan Key") {
                            saveAPIKey()
                        }
                        .buttonStyle(.bordered)
                    }

                    if let saveStatus {
                        Text(saveStatus)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text(
                        appState.hasAPIKey
                            ? "API key terdeteksi di Keychain. Suara \(draftSettings.geminiVoice.rawValue) siap diputar via Gemini TTS API (chat tetap bisa memakai AGY CLI)."
                            : "Suara Fola–Tari adalah suara cloud Gemini TTS. Masukkan Gemini API Key di atas agar aktif — tanpa key akan fallback ke suara lokal macOS."
                    )
                    .font(.caption2)
                    .foregroundStyle(appState.hasAPIKey ? Color.secondary : Color.orange)
                } else {
                    Picker("Suara AI (Inggris)", selection: $draftSettings.voiceIdentifier) {
                        Text("Default (en-US)").tag(String?.none)
                        ForEach(TTSService.englishVoices, id: \.identifier) { voice in
                            Text("\(voice.name) (\(voice.language))")
                                .tag(Optional(voice.identifier))
                        }
                    }
                }

                Toggle("Atur kecepatan bicara manual", isOn: $draftSettings.useCustomSpeechRate)

                if draftSettings.useCustomSpeechRate {
                    HStack {
                        Text("Lambat")
                            .font(.caption2)
                        Slider(value: $draftSettings.customSpeechRate, in: 0.35...0.65)
                        Text("Cepat")
                            .font(.caption2)
                    }
                }

                Button("Tes Suara") {
                    ttsService.speak(
                        "Hello! I am FluentMate, ready to practice English with you.",
                        rate: draftSettings.effectiveSpeechRate,
                        voiceIdentifier: draftSettings.voiceIdentifier,
                        engine: draftSettings.ttsEngine,
                        geminiVoice: draftSettings.geminiVoice,
                        geminiTTSModel: draftSettings.geminiTTSModel,
                        apiKey: apiKeyInput.isEmpty ? appState.loadAPIKey() : apiKeyInput
                    )
                }

                if let status = ttsService.lastStatusMessage {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }

            Section("Tray & Live Activity") {
                Toggle("Jalankan otomatis saat Mac menyala (Start on Startup)", isOn: Binding(
                    get: { launchAtLogin },
                    set: { toggleLaunchAtLogin($0) }
                ))
                if let launchAtLoginStatus {
                    Text(launchAtLoginStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Toggle("Tutup jendela ke Menu Bar (Close to Tray)", isOn: $draftSettings.closeToTray)
                Toggle("Tampilkan Live Activity", isOn: $draftSettings.showNotchLiveActivity)
                Toggle("Tampilkan terjemahan Bahasa Indonesia", isOn: $draftSettings.showTranslationInNotch)
                Picker("Ukuran Live Activity", selection: $draftSettings.liveActivityWidth) {
                    ForEach(LiveActivityWidth.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                Text("Saat aktif, Voice Call dan balasan Auto-Speak menampilkan percakapan bahasa Inggris beserta terjemahan di pojok kanan atas layar.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 620)
        .onAppear {
            apiKeyInput = appState.loadAPIKey()
            draftSettings = appState.settings
            launchAtLogin = LaunchAtLoginManager.isEnabled
            launchAtLoginStatus = LaunchAtLoginManager.statusDescriptionID
        }
        .onChange(of: draftSettings) { _, newValue in
            appState.updateSettings(newValue)
        }
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginManager.setEnabled(enabled)
            launchAtLogin = LaunchAtLoginManager.isEnabled
            launchAtLoginStatus = LaunchAtLoginManager.statusDescriptionID
        } catch {
            launchAtLogin = LaunchAtLoginManager.isEnabled
            launchAtLoginStatus = "Gagal mengubah Start on Startup: \(error.localizedDescription)"
        }
    }

    private func saveAPIKey() {
        do {
            try appState.saveAPIKey(apiKeyInput)
            saveStatus = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "API key dihapus."
                : "Tersimpan di Keychain."
        } catch {
            saveStatus = error.localizedDescription
        }
    }

    private func fetchModels() {
        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        isLoadingModels = true
        modelStatus = "Mengambil daftar model aktif..."
        Task {
            do {
                let models = try await GeminiClient().listAvailableModels(apiKey: key)
                liveModels = models
                modelStatus = models.isEmpty
                    ? "Tidak ada model Gemini yang ditemukan."
                    : "Ditemukan \(models.count) model aktif. Klik \"Pilih\" untuk mengganti."
            } catch {
                modelStatus = error.localizedDescription
            }
            isLoadingModels = false
        }
    }
}
