import AppKit
import Combine
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    // MARK: - Playback & Selection State
    @Published var currentSurahId: Int {
        didSet { UserDefaults.standard.set(currentSurahId, forKey: Keys.lastSurahId) }
    }
    @Published var currentAyah: Int {
        didSet { UserDefaults.standard.set(currentAyah, forKey: Keys.lastAyah) }
    }
    @Published var currentReciterId: String {
        didSet { UserDefaults.standard.set(currentReciterId, forKey: Keys.lastReciterId) }
    }
    @Published var isPlaying: Bool = false
    @Published var playbackProgress: Double = 0
    @Published var currentTimeFormatted: String = "0:00"
    @Published var totalTimeFormatted: String = "0:00"
    @Published var isLoadingAudio: Bool = false
    @Published var loadingStatusText: String? = nil
    @Published var loadingProgress: Double? = nil

    // MARK: - Notch Drawer & Settings View State
    @Published var openTrigger: NotchOpenTrigger = .none
    var isDrawerOpen: Bool { openTrigger != .none }
    @Published var isShowingSettings: Bool = false

    // MARK: - Expanded Window State
    @Published var isExpandedWindowOpen: Bool = false

    // MARK: - Settings
    @Published var openOnHoverEnabled: Bool {
        didSet { UserDefaults.standard.set(openOnHoverEnabled, forKey: Keys.openOnHoverEnabled) }
    }
    @Published var soundEffectsEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEffectsEnabled, forKey: Keys.soundEffectsEnabled) }
    }
    @Published var hotkeyBinding: HotkeyBinding {
        didSet {
            if let data = try? JSONEncoder().encode(hotkeyBinding) {
                UserDefaults.standard.set(data, forKey: Keys.hotkeyBinding)
            }
            onHotkeyChanged?(hotkeyBinding)
        }
    }

    // MARK: - Services
    let dataStore: QuranDataStore
    private(set) var audioPlayer: AudioPlayerManager!
    private(set) var munajjamEngine: MunajjamEngine!

    var onToggleExpandedWindow: (() -> Void)?
    var onHotkeyChanged: ((HotkeyBinding) -> Void)?

    var currentChapterName: String {
        dataStore.chapter(for: currentSurahId)?.nameSimple ?? "Al-Fatihah"
    }

    private enum Keys {
        static let lastSurahId = "notchQuran.lastSurahId"
        static let lastAyah = "notchQuran.lastAyah"
        static let lastReciterId = "notchQuran.lastReciterId"
        static let openOnHoverEnabled = "notchQuran.openOnHoverEnabled"
        static let soundEffectsEnabled = "notchQuran.soundEffectsEnabled"
        static let hotkeyBinding = "notchQuran.hotkeyBinding.v2"
    }

    init() {
        let defaults = UserDefaults.standard
        let savedSurah = defaults.integer(forKey: Keys.lastSurahId)
        self.currentSurahId = savedSurah > 0 ? savedSurah : 1

        let savedAyah = defaults.integer(forKey: Keys.lastAyah)
        self.currentAyah = savedAyah > 0 ? savedAyah : 1

        self.currentReciterId = defaults.string(forKey: Keys.lastReciterId) ?? QuranDataStore.builtInReciterId

        if defaults.object(forKey: Keys.openOnHoverEnabled) != nil {
            self.openOnHoverEnabled = defaults.bool(forKey: Keys.openOnHoverEnabled)
        } else {
            self.openOnHoverEnabled = true
        }

        if defaults.object(forKey: Keys.soundEffectsEnabled) != nil {
            self.soundEffectsEnabled = defaults.bool(forKey: Keys.soundEffectsEnabled)
        } else {
            self.soundEffectsEnabled = true
        }

        if let data = defaults.data(forKey: Keys.hotkeyBinding),
           let decoded = try? JSONDecoder().decode(HotkeyBinding.self, from: data) {
            self.hotkeyBinding = decoded
        } else {
            self.hotkeyBinding = .defaultBinding
        }

        let store = QuranDataStore()
        self.dataStore = store
        self.audioPlayer = AudioPlayerManager(appState: self, dataStore: store)
        self.munajjamEngine = MunajjamEngine(appState: self, dataStore: store)
    }

    func togglePlayPause() {
        audioPlayer.togglePlayPause()
    }

    func requestExpandWindow() {
        openTrigger = .none
        onToggleExpandedWindow?()
    }
}
