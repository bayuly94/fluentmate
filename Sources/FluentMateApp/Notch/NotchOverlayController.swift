import AppKit
import FluentMateCore
import Observation
import SwiftUI

public enum NotchPresentationMode: Equatable {
    case hidden
    case compact
    case expanded
}

@MainActor
@Observable
public final class NotchOverlayController {
    public var mode: NotchPresentationMode = .hidden
    public var metrics: NotchMetrics = NotchGeometry.currentMetrics()
    public var measuredHeight: CGFloat = 120
    public var preferredWidth: CGFloat = NotchMetrics.defaultOverlayWidth

    /// Temporary subtitle state for non-call TTS playback (e.g., Chat Auto-Speak).
    public var standaloneSubtitleEN: String = ""
    public var standaloneSubtitleID: String?
    public var isStandaloneSpeaking: Bool = false

    public var isHovering: Bool = false

    private var panel: NotchOverlayPanel?
    private var autoHideTask: Task<Void, Never>?
    private var screenObserver: NSObjectProtocol?

    public init() {}

    public func attach(
        appState: AppState,
        voiceController: RealtimeVoiceController,
        ttsService: TTSService,
        onOpenApp: @escaping () -> Void
    ) {
        if panel == nil {
            metrics = NotchGeometry.currentMetrics()
            let initialFrame = metrics.panelFrame(forExpanded: false, measuredHeight: measuredHeight)
            let overlay = NotchOverlayPanel(contentRect: initialFrame)

            let rootView = NotchLiveActivityView(
                onOpenApp: onOpenApp,
                onDismiss: { [weak self] in
                    self?.hideStandalone()
                }
            )
            .environment(appState)
            .environment(voiceController)
            .environment(ttsService)
            .environment(self)

            let hosting = NSHostingView(rootView: rootView)
            hosting.frame = CGRect(origin: .zero, size: initialFrame.size)
            hosting.autoresizingMask = [.width, .height]
            overlay.contentView = hosting
            panel = overlay
        }

        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshScreenMetrics()
                }
            }
        }
    }

    public func refreshScreenMetrics() {
        metrics = NotchGeometry.currentMetrics()
        if mode != .hidden {
            updatePanelFrame(expanded: mode == .expanded, animated: false)
        }
    }

    public func updatePreferredWidth(_ width: CGFloat) {
        guard abs(width - preferredWidth) >= 2 else { return }
        preferredWidth = width
        if mode == .expanded {
            updatePanelFrame(expanded: true, animated: true)
        }
    }

    public func updateContentHeight(_ newHeight: CGFloat) {
        let rounded = ceil(max(42, newHeight))
        guard abs(rounded - measuredHeight) >= 2 else { return }
        measuredHeight = rounded
        if mode == .expanded {
            updatePanelFrame(expanded: true, animated: true)
        }
    }

    public func syncWithState(
        enabled: Bool,
        isCallActive: Bool,
        phase: VoiceCallPhase
    ) {
        guard enabled else {
            hideImmediately()
            return
        }

        if isCallActive {
            autoHideTask?.cancel()
            isStandaloneSpeaking = false
            switch phase {
            case .speaking, .thinking, .error, .listening:
                setMode(.expanded)
            case .muted:
                setMode(isHovering ? .expanded : .compact)
            case .idle:
                setMode(.compact)
            }
        } else if isStandaloneSpeaking {
            setMode(.expanded)
        } else {
            setMode(.hidden)
        }
    }

    public func showStandaloneSpeech(
        textEN: String,
        translationID: String?,
        enabled: Bool
    ) {
        guard enabled else { return }
        autoHideTask?.cancel()
        standaloneSubtitleEN = textEN
        standaloneSubtitleID = translationID
        isStandaloneSpeaking = true
        setMode(.expanded)
    }

    public func finishStandaloneSpeech(afterDelay seconds: Double = 2.0) {
        autoHideTask?.cancel()
        guard isStandaloneSpeaking else { return }
        autoHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.hideStandalone()
        }
    }

    public func hideStandalone() {
        autoHideTask?.cancel()
        isStandaloneSpeaking = false
        standaloneSubtitleEN = ""
        standaloneSubtitleID = nil
        if mode != .hidden {
            setMode(.hidden)
        }
    }

    public func setHovering(_ hovering: Bool, isCallActive: Bool) {
        isHovering = hovering
        if hovering && mode == .compact {
            setMode(.expanded)
        }
    }

    public func hideImmediately() {
        autoHideTask?.cancel()
        isStandaloneSpeaking = false
        mode = .hidden
        panel?.orderOut(nil)
    }

    private func setMode(_ newMode: NotchPresentationMode) {
        guard let panel else { return }
        if newMode == .hidden {
            mode = .hidden
            panel.orderOut(nil)
            return
        }

        let wasHidden = (mode == .hidden)
        mode = newMode
        let expanded = (newMode == .expanded)
        updatePanelFrame(expanded: expanded, animated: !wasHidden)
        panel.orderFrontRegardless()
    }

    private func updatePanelFrame(expanded: Bool, animated: Bool) {
        guard let panel else { return }
        let targetFrame = metrics.panelFrame(
            forExpanded: expanded,
            measuredHeight: measuredHeight,
            preferredWidth: preferredWidth
        )
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrame(targetFrame, display: true)
        }
    }
}
