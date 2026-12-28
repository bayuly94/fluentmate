import Foundation

public enum AIProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case agy
    case geminiAPI

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .agy: return "AGY CLI (Tanpa API Key)"
        case .geminiAPI: return "Google Gemini API"
        }
    }
}

public enum TTSEngine: String, CaseIterable, Codable, Identifiable, Sendable {
    case macOSLocal
    case geminiTTS

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .macOSLocal: return "macOS Lokal (Offline / Gratis)"
        case .geminiTTS: return "Gemini TTS (Fola, Arlo, dll.)"
        }
    }
}

public enum GeminiVoice: String, CaseIterable, Codable, Identifiable, Sendable {
    case fola = "Fola"
    case arlo = "Arlo"
    case cleo = "Cleo"
    case finn = "Finn"
    case gero = "Gero"
    case lora = "Lora"
    case neno = "Neno"
    case olin = "Olin"
    case tari = "Tari"

    public var id: String { rawValue }

    public var descriptionID: String {
        switch self {
        case .fola: return "Perempuan · Jernih, ramah & artikulatif"
        case .arlo: return "Laki-laki · Rendah, tegas & percaya diri"
        case .cleo: return "Perempuan · Hangat & bersahabat"
        case .finn: return "Laki-laki · Rendah & mudah didekati"
        case .gero: return "Laki-laki · Jernih, gaya asisten digital"
        case .lora: return "Perempuan · Sedang, jelas & natural"
        case .neno: return "Laki-laki · Sangat dalam & berwibawa"
        case .olin: return "Laki-laki · Ringan, presisi & tajam"
        case .tari: return "Perempuan · Percaya diri & jelas"
        }
    }
}

public enum VoiceCallMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case geminiLive
    case agyTurnBased

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .geminiLive: return "Gemini Live (Realtime Full-Duplex)"
        case .agyTurnBased: return "AGY CLI (Turn-Based / Tanpa API Key)"
        }
    }
}

public enum LiveActivityWidth: String, CaseIterable, Codable, Identifiable, Sendable {
    case compact
    case medium
    case wide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: return "Ringkas"
        case .medium: return "Sedang"
        case .wide: return "Lebar"
        }
    }

    public var points: Double {
        switch self {
        case .compact: return 340
        case .medium: return 400
        case .wide: return 480
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var provider: AIProvider
    public var agyPath: String
    public var agyModel: String

    public var model: String
    public var level: ProficiencyLevel
    public var strictness: CorrectionStrictness
    public var autoSpeak: Bool
    public var autoSendVoice: Bool
    public var useCustomSpeechRate: Bool
    public var customSpeechRate: Float
    public var voiceIdentifier: String?
    public var voiceSilenceSeconds: Double
    public var speakCorrectionInVoice: Bool
    public var closeToTray: Bool
    public var showNotchLiveActivity: Bool
    public var showTranslationInNotch: Bool
    public var liveActivityWidth: LiveActivityWidth
    public var voiceCallMode: VoiceCallMode
    public var geminiLiveModel: String
    public var ttsEngine: TTSEngine
    public var geminiVoice: GeminiVoice
    public var geminiTTSModel: String

    public init(
        provider: AIProvider = .agy,
        agyPath: String = "/Users/macbookpro/.local/bin/agy",
        agyModel: String = "",
        model: String = "gemini-3.8-flash",
        level: ProficiencyLevel = .beginner,
        strictness: CorrectionStrictness = .balanced,
        autoSpeak: Bool = true,
        autoSendVoice: Bool = false,
        useCustomSpeechRate: Bool = false,
        customSpeechRate: Float = 0.48,
        voiceIdentifier: String? = nil,
        voiceSilenceSeconds: Double = 1.1,
        speakCorrectionInVoice: Bool = true,
        closeToTray: Bool = true,
        showNotchLiveActivity: Bool = true,
        showTranslationInNotch: Bool = true,
        liveActivityWidth: LiveActivityWidth = .medium,
        voiceCallMode: VoiceCallMode = .geminiLive,
        geminiLiveModel: String = "models/gemini-2.5-flash-native-audio-preview-12-2025",
        ttsEngine: TTSEngine = .macOSLocal,
        geminiVoice: GeminiVoice = .fola,
        geminiTTSModel: String = "gemini-3.8-flash-tts"
    ) {
        self.provider = provider
        self.agyPath = agyPath
        self.agyModel = agyModel
        self.model = model
        self.level = level
        self.strictness = strictness
        self.autoSpeak = autoSpeak
        self.autoSendVoice = autoSendVoice
        self.useCustomSpeechRate = useCustomSpeechRate
        self.customSpeechRate = customSpeechRate
        self.voiceIdentifier = voiceIdentifier
        self.voiceSilenceSeconds = voiceSilenceSeconds
        self.speakCorrectionInVoice = speakCorrectionInVoice
        self.closeToTray = closeToTray
        self.showNotchLiveActivity = showNotchLiveActivity
        self.showTranslationInNotch = showTranslationInNotch
        self.liveActivityWidth = liveActivityWidth
        self.voiceCallMode = voiceCallMode
        self.geminiLiveModel = geminiLiveModel
        self.ttsEngine = ttsEngine
        self.geminiVoice = geminiVoice
        self.geminiTTSModel = geminiTTSModel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.provider = (try? c.decodeIfPresent(AIProvider.self, forKey: .provider)) ?? .agy
        self.agyPath = try c.decodeIfPresent(String.self, forKey: .agyPath) ?? "/Users/macbookpro/.local/bin/agy"
        self.agyModel = try c.decodeIfPresent(String.self, forKey: .agyModel) ?? ""
        self.model = try c.decodeIfPresent(String.self, forKey: .model) ?? "gemini-3.8-flash"
        self.level = try c.decodeIfPresent(ProficiencyLevel.self, forKey: .level) ?? .beginner
        self.strictness = try c.decodeIfPresent(CorrectionStrictness.self, forKey: .strictness) ?? .balanced
        self.autoSpeak = try c.decodeIfPresent(Bool.self, forKey: .autoSpeak) ?? true
        self.autoSendVoice = try c.decodeIfPresent(Bool.self, forKey: .autoSendVoice) ?? false
        self.useCustomSpeechRate = try c.decodeIfPresent(Bool.self, forKey: .useCustomSpeechRate) ?? false
        self.customSpeechRate = try c.decodeIfPresent(Float.self, forKey: .customSpeechRate) ?? 0.48
        self.voiceIdentifier = try c.decodeIfPresent(String.self, forKey: .voiceIdentifier)
        self.voiceSilenceSeconds = try c.decodeIfPresent(Double.self, forKey: .voiceSilenceSeconds) ?? 1.1
        self.speakCorrectionInVoice = try c.decodeIfPresent(Bool.self, forKey: .speakCorrectionInVoice) ?? true
        self.closeToTray = try c.decodeIfPresent(Bool.self, forKey: .closeToTray) ?? true
        self.showNotchLiveActivity = try c.decodeIfPresent(Bool.self, forKey: .showNotchLiveActivity) ?? true
        self.showTranslationInNotch = try c.decodeIfPresent(Bool.self, forKey: .showTranslationInNotch) ?? true
        self.liveActivityWidth = (try? c.decodeIfPresent(LiveActivityWidth.self, forKey: .liveActivityWidth)) ?? .medium
        self.voiceCallMode = (try? c.decodeIfPresent(VoiceCallMode.self, forKey: .voiceCallMode)) ?? .geminiLive
        self.geminiLiveModel = try c.decodeIfPresent(String.self, forKey: .geminiLiveModel) ?? "models/gemini-2.5-flash-native-audio-preview-12-2025"
        self.ttsEngine = (try? c.decodeIfPresent(TTSEngine.self, forKey: .ttsEngine)) ?? .macOSLocal
        self.geminiVoice = (try? c.decodeIfPresent(GeminiVoice.self, forKey: .geminiVoice)) ?? .fola
        let decodedTTSModel = try c.decodeIfPresent(String.self, forKey: .geminiTTSModel)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let decodedTTSModel, !decodedTTSModel.isEmpty, decodedTTSModel != "gemini-2.5-flash-preview-tts" {
            self.geminiTTSModel = decodedTTSModel
        } else {
            self.geminiTTSModel = "gemini-3.8-flash-tts"
        }
    }

    public var effectiveSpeechRate: Float {
        useCustomSpeechRate ? customSpeechRate : level.defaultSpeechRate
    }
}
