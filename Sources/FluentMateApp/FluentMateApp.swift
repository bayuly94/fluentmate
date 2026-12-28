import AppKit
import FluentMateCore
import SwiftUI

@main
struct FluentMateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @State private var appState = AppState()
    @State private var ttsService = TTSService()
    @State private var voiceController = RealtimeVoiceController()
    @State private var notchController = NotchOverlayController()

    private var menuBarIconName: String {
        if voiceController.isCallActive {
            switch voiceController.phase {
            case .listening: return "waveform.circle.fill"
            case .speaking: return "speaker.wave.2.circle.fill"
            case .thinking: return "ellipsis.circle.fill"
            case .muted: return "mic.slash.circle.fill"
            default: return "waveform.circle"
            }
        }
        return ttsService.isSpeaking ? "speaker.wave.2.fill" : "waveform"
    }

    var body: some Scene {
        WindowGroup("FluentMate") {
            MainView()
                .environment(appState)
                .environment(ttsService)
                .environment(voiceController)
                .environment(notchController)
                .frame(minWidth: 880, minHeight: 580)
                .background(WindowAccessor { window in
                    appDelegate.registerMainWindow(window)
                })
                .onAppear {
                    configureBridges()
                }
                .onChange(of: voiceController.phase) { _, newPhase in
                    notchController.syncWithState(
                        enabled: appState.settings.showNotchLiveActivity,
                        isCallActive: voiceController.isCallActive,
                        phase: newPhase
                    )
                }
                .onChange(of: voiceController.isCallActive) { _, isActive in
                    notchController.syncWithState(
                        enabled: appState.settings.showNotchLiveActivity,
                        isCallActive: isActive,
                        phase: voiceController.phase
                    )
                }
                .onChange(of: appState.settings.showNotchLiveActivity) { _, enabled in
                    notchController.syncWithState(
                        enabled: enabled,
                        isCallActive: voiceController.isCallActive,
                        phase: voiceController.phase
                    )
                }
                .onChange(of: appState.settings.liveActivityWidth) { _, newWidth in
                    notchController.updatePreferredWidth(CGFloat(newWidth.points))
                }
                .onChange(of: ttsService.isSpeaking) { _, _ in
                    // Keep standalone translation card visible until the user dismisses it
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1080, height: 700)

        Settings {
            SettingsView()
                .environment(appState)
                .environment(ttsService)
        }

        MenuBarExtra("FluentMate", systemImage: menuBarIconName) {
            VStack(alignment: .leading, spacing: 2) {
                Text(voiceController.isCallActive ? "Voice: \(voiceController.phase.statusLabelID)" : appState.providerStatusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            Button(voiceController.isCallActive ? "Akhiri Voice Call" : "Mulai Voice Call") {
                configureBridges()
                if voiceController.isCallActive {
                    voiceController.endCall()
                } else {
                    voiceController.startCall(appState: appState, ttsService: ttsService)
                }
            }
            .disabled(!appState.isReadyToChat && !voiceController.isCallActive)

            if voiceController.isCallActive {
                Button(voiceController.phase == .muted ? "Lanjutkan Mikrofon" : "Mute Mikrofon") {
                    voiceController.toggleMute()
                }
            }

            Divider()

            Toggle(
                "Tampilkan Live Activity",
                isOn: Binding(
                    get: { appState.settings.showNotchLiveActivity },
                    set: { newValue in
                        var updated = appState.settings
                        updated.showNotchLiveActivity = newValue
                        appState.updateSettings(updated)
                    }
                )
            )

            Toggle(
                "Tampilkan Terjemahan",
                isOn: Binding(
                    get: { appState.settings.showTranslationInNotch },
                    set: { newValue in
                        var updated = appState.settings
                        updated.showTranslationInNotch = newValue
                        appState.updateSettings(updated)
                    }
                )
            )

            Divider()

            Button("Buka FluentMate") {
                appDelegate.showMainWindow()
            }

            SettingsLink {
                Text("Settings...")
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("Keluar") {
                voiceController.endCall()
                notchController.hideImmediately()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func configureBridges() {
        appDelegate.closeToTrayEnabled = { [appState] in
            appState.settings.closeToTray
        }

        notchController.updatePreferredWidth(CGFloat(appState.settings.liveActivityWidth.points))
        notchController.attach(
            appState: appState,
            voiceController: voiceController,
            ttsService: ttsService,
            onOpenApp: { [appDelegate] in
                appDelegate.showMainWindow()
            }
        )

        appState.onSpeakText = { [ttsService, appState, notchController, voiceController] text in
            if !voiceController.isCallActive {
                notchController.showStandaloneSpeech(
                    textEN: text,
                    translationID: nil,
                    enabled: appState.settings.showNotchLiveActivity
                )
            }
            ttsService.speak(
                text,
                rate: appState.settings.effectiveSpeechRate,
                voiceIdentifier: appState.settings.voiceIdentifier,
                engine: appState.settings.ttsEngine,
                geminiVoice: appState.settings.geminiVoice,
                geminiTTSModel: appState.settings.geminiTTSModel,
                apiKey: appState.loadAPIKey()
            )
        }

        appState.onSpeakWithTranslation = { [ttsService, appState, notchController, voiceController] text, translationID in
            if !voiceController.isCallActive {
                notchController.showStandaloneSpeech(
                    textEN: text,
                    translationID: translationID,
                    enabled: appState.settings.showNotchLiveActivity
                )
            }
            ttsService.speak(
                text,
                rate: appState.settings.effectiveSpeechRate,
                voiceIdentifier: appState.settings.voiceIdentifier,
                engine: appState.settings.ttsEngine,
                geminiVoice: appState.settings.geminiVoice,
                geminiTTSModel: appState.settings.geminiTTSModel,
                apiKey: appState.loadAPIKey()
            )
        }
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let onWindowAvailable: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                onWindowAvailable(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onWindowAvailable(window)
            }
        }
    }
}
