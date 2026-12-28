import Foundation
import SwiftUI

enum STTModel: String, CaseIterable, Identifiable, Codable {
    case tinyASR = "tinyasr"
    case whisperTurbo = "whisper-turbo"
    case parakeetV3 = "parakeet-v3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tinyASR: return "TinyASR"
        case .whisperTurbo: return "Whisper v3 Turbo"
        case .parakeetV3: return "Parakeet v3"
        }
    }

    var shortTitle: String { title }
}

enum HotkeyMode: String, CaseIterable, Identifiable, Codable {
    case smart = "smart"
    case hold = "hold"
    case toggle = "toggle"

    var id: String { rawValue }
}

enum MenuScreen: Equatable {
    case ready
    case history
    case dictionary
    case settings
    case shortcut
    case languages
    case addLanguages
    case about
}

enum ShortcutCaptureState: Equatable {
    case waiting
    case conflict(ShortcutBinding, String)
    case confirm(ShortcutBinding)
}

enum DictationPhase: Equatable {
    case idle
    case recording(isLockedToggle: Bool)
    case transcribing
    case done(totalMs: Int)
    case error(String)

    var isRecording: Bool {
        if case .recording = self { return true }
        return false
    }

    var isBusy: Bool {
        if case .transcribing = self { return true }
        return false
    }
}

struct DictationEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let text: String
    let sttMs: Int
    let model: String

    var totalMs: Int { sttMs }

    var wordCount: Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        text: String,
        sttMs: Int,
        model: String
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.sttMs = sttMs
        self.model = model
    }
}

struct CatalogLanguage: Identifiable, Equatable {
    let id: String
    let nativeName: String
    let englishName: String
    let sizeMB: Int
}

@MainActor
final class AppState: ObservableObject {
    static let defaultDictionary: [String] = [
        "Figma", "Astra", "Midjourney", "Untype", "Framer", "ThreeJS",
        "Tilda", "Antigravity", "DS-23", "Max Shirko", "Telegram",
        "Claude", "Gemini", "Swift", "Notion", "Safari", "TinyASR"
    ]

    static let installedLanguages: [(code: String, label: String)] = [
        ("auto", "Auto"),
        ("ru", "Русский"),
        ("uk", "Українська"),
        ("en", "English")
    ]

    static let catalogLanguages: [CatalogLanguage] = [
        CatalogLanguage(id: "de", nativeName: "Deutsch", englishName: "German", sizeMB: 35),
        CatalogLanguage(id: "es", nativeName: "Español", englishName: "Spanish", sizeMB: 34),
        CatalogLanguage(id: "pl", nativeName: "Polski", englishName: "Polish", sizeMB: 32),
        CatalogLanguage(id: "fr", nativeName: "Français", englishName: "French", sizeMB: 36),
        CatalogLanguage(id: "it", nativeName: "Italiano", englishName: "Italian", sizeMB: 33),
        CatalogLanguage(id: "pt", nativeName: "Português", englishName: "Portuguese", sizeMB: 34),
        CatalogLanguage(id: "nl", nativeName: "Nederlands", englishName: "Dutch", sizeMB: 33),
        CatalogLanguage(id: "tr", nativeName: "Türkçe", englishName: "Turkish", sizeMB: 34),
        CatalogLanguage(id: "ja", nativeName: "日本語", englishName: "Japanese", sizeMB: 37),
        CatalogLanguage(id: "ko", nativeName: "한국어", englishName: "Korean", sizeMB: 36),
        CatalogLanguage(id: "zh", nativeName: "中文", englishName: "Chinese", sizeMB: 38),
        CatalogLanguage(id: "ar", nativeName: "العربية", englishName: "Arabic", sizeMB: 36),
        CatalogLanguage(id: "cs", nativeName: "Čeština", englishName: "Czech", sizeMB: 32),
        CatalogLanguage(id: "sv", nativeName: "Svenska", englishName: "Swedish", sizeMB: 33),
        CatalogLanguage(id: "he", nativeName: "עברית", englishName: "Hebrew", sizeMB: 34)
    ]

    private let defaults = UserDefaults.standard

    @Published var sttModel: STTModel {
        didSet { defaults.set(sttModel.rawValue, forKey: "untype.sttModel") }
    }
    @Published var hotkeyMode: HotkeyMode {
        didSet { defaults.set(hotkeyMode.rawValue, forKey: "untype.hotkeyMode") }
    }
    @Published var shortcut: ShortcutBinding {
        didSet {
            if let data = try? JSONEncoder().encode(shortcut) {
                defaults.set(data, forKey: "untype.shortcut")
            }
        }
    }
    @Published var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: "untype.soundEnabled") }
    }
    @Published var language: String {
        didSet { defaults.set(language, forKey: "untype.language") }
    }
    @Published var launchAtLogin: Bool
    @Published var selectedMicUID: String {
        didSet { defaults.set(selectedMicUID, forKey: "untype.selectedMicUID") }
    }
    @Published var availableMics: [AudioInputDevice] = []

    @Published var dictionary: [String] {
        didSet { defaults.set(dictionary, forKey: "untype.dictionary") }
    }
    @Published var history: [DictationEntry] {
        didSet {
            if let data = try? JSONEncoder().encode(history) {
                defaults.set(data, forKey: "untype.history")
            }
        }
    }

    @Published var phase: DictationPhase = .idle
    @Published var activeScreen: MenuScreen = .ready
    @Published var shortcutCapture: ShortcutCaptureState = .waiting
    @Published var engineReady: Bool = false
    @Published var engineStatus: String = "Starting..."
    @Published var hasAccessibility: Bool = false
    @Published var hasMicrophone: Bool = false

    @Published var audioLevel: Float = 0.0
    @Published var smoothedLevel: Float = 0.0
    @Published var dialPeak: CGFloat = 0.0
    var dialLastTime: TimeInterval = 0.0

    @Published var recordingStartedAt: Date?
    @Published var expandedHistoryID: UUID?
    @Published var copiedHistoryID: UUID?
    @Published var newWordDraft: String = ""
    @Published var languageSearchQuery: String = ""
    @Published var languageNotice: String?
    @Published var hoveredID: String?

    init() {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: "untype.sttModel"), let m = STTModel(rawValue: raw) {
            self.sttModel = m
        } else {
            self.sttModel = .tinyASR
        }
        if let raw = d.string(forKey: "untype.hotkeyMode"), let h = HotkeyMode(rawValue: raw) {
            self.hotkeyMode = h
        } else {
            self.hotkeyMode = .smart
        }
        if let data = d.data(forKey: "untype.shortcut"),
           let decoded = try? JSONDecoder().decode(ShortcutBinding.self, from: data) {
            self.shortcut = decoded
        } else {
            self.shortcut = .rightOption
        }
        if d.object(forKey: "untype.soundEnabled") != nil {
            self.soundEnabled = d.bool(forKey: "untype.soundEnabled")
        } else {
            self.soundEnabled = false
        }
        self.language = d.string(forKey: "untype.language") ?? "auto"
        self.selectedMicUID = d.string(forKey: "untype.selectedMicUID") ?? "system"

        let plistPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/me.maxshirko.untype.plist").path
        self.launchAtLogin = FileManager.default.fileExists(atPath: plistPath)

        if let savedDict = d.stringArray(forKey: "untype.dictionary") {
            self.dictionary = savedDict
        } else {
            self.dictionary = Self.defaultDictionary
        }

        if let data = d.data(forKey: "untype.history"),
           let decoded = try? JSONDecoder().decode([DictationEntry].self, from: data) {
            self.history = decoded
        } else {
            self.history = []
        }

        self.availableMics = AudioRecorder.availableInputDevices()
    }

    var currentLanguageLabel: String {
        if language == "auto" { return L10n.autoLanguage }
        return Self.installedLanguages.first(where: { $0.code == language })?.label ?? L10n.autoLanguage
    }

    var activeMicShortName: String {
        let name: String
        if selectedMicUID == "system" {
            name = availableMics.first?.name ?? "System Mic"
        } else {
            name = availableMics.first(where: { $0.uid == selectedMicUID })?.name ?? "System Mic"
        }
        return name
            .replacingOccurrences(of: "NT-USB ", with: "")
            .replacingOccurrences(of: "Microphone", with: "Mic")
            .replacingOccurrences(of: "Микрофон ", with: "")
    }

    func refreshMics() {
        availableMics = AudioRecorder.availableInputDevices()
    }

    func addHistory(_ entry: DictationEntry) {
        history.insert(entry, at: 0)
        if history.count > 30 {
            history = Array(history.prefix(30))
        }
    }

    func clearHistory() {
        history.removeAll()
        expandedHistoryID = nil
        copiedHistoryID = nil
    }

    func pushLevel(_ rms: Float) {
        let normalized = min(1.0, max(0.0, (rms - 0.004) * 11.5))
        audioLevel = normalized
        // Smooth analog VU-meter ballistics (faster rise, weighted calm decay)
        let alpha: Float = normalized > smoothedLevel ? 0.18 : 0.08
        smoothedLevel = smoothedLevel + (normalized - smoothedLevel) * alpha

        let now = Date().timeIntervalSinceReferenceDate
        let dt = now - dialLastTime
        let levelCG = CGFloat(smoothedLevel)
        if dt < 0 || dt > 1.0 {
            dialPeak = levelCG
        } else {
            dialPeak = max(levelCG, max(0, dialPeak - CGFloat(dt) * 0.18))
        }
        dialLastTime = now
    }

    func resetLevels() {
        audioLevel = 0
        smoothedLevel = 0
        dialPeak = 0
        dialLastTime = 0
    }
}
