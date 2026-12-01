import AppKit
import AVFoundation
import MediaPlayer

@MainActor
final class AudioPlayerManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    private unowned let appState: AppState
    private unowned let dataStore: QuranDataStore

    private var audioPlayer: AVAudioPlayer?
    private var avPlayer: AVPlayer?
    private var avEndObserver: NSObjectProtocol?
    private var progressTimer: Timer?
    private var loadedSurahId: Int?
    private var loadedReciterId: String?
    private var currentTimestamps: [AyahTimestamp] = []

    init(appState: AppState, dataStore: QuranDataStore) {
        self.appState = appState
        self.dataStore = dataStore
        super.init()
        setupRemoteCommands()
    }

    deinit {
        progressTimer?.invalidate()
        if let avEndObserver {
            NotificationCenter.default.removeObserver(avEndObserver)
        }
    }

    private var hasActivePlayer: Bool {
        audioPlayer != nil || avPlayer != nil
    }

    private var isCurrentlyPlaying: Bool {
        if let audioPlayer { return audioPlayer.isPlaying }
        if let avPlayer { return avPlayer.rate > 0 }
        return false
    }

    // MARK: - Playback Controls
    func togglePlayPause() {
        if hasActivePlayer,
           loadedSurahId == appState.currentSurahId,
           loadedReciterId == appState.currentReciterId {
            if isCurrentlyPlaying {
                pause()
            } else {
                resume()
            }
        } else {
            play(surahId: appState.currentSurahId, ayah: appState.currentAyah, reciterId: appState.currentReciterId)
        }
    }

    func play(surahId: Int, ayah: Int = 1, reciterId: String? = nil) {
        let targetReciter = reciterId ?? appState.currentReciterId
        appState.currentSurahId = surahId
        appState.currentReciterId = targetReciter

        guard let audioURL = dataStore.audioURL(reciterId: targetReciter, surahId: surahId) else {
            stopAndClearPlayer()
            appState.currentAyah = ayah
            appState.isLoadingAudio = false
            let reciterName = dataStore.reciters.first(where: { $0.id == targetReciter })?.name ?? targetReciter
            appState.loadingStatusText = "Surah \(surahId) not available for \(reciterName)."
            return
        }

        let needsReload = (loadedSurahId != surahId) || (loadedReciterId != targetReciter) || !hasActivePlayer
        if needsReload {
            stopAndClearPlayer()
            appState.isLoadingAudio = true
            appState.loadingProgress = nil
            appState.loadingStatusText = "Loading \(dataStore.chapter(for: surahId)?.nameSimple ?? "Surah \(surahId)")..."

            if let newPlayer = try? AVAudioPlayer(contentsOf: audioURL), newPlayer.prepareToPlay() {
                newPlayer.delegate = self
                newPlayer.volume = 1.0
                self.audioPlayer = newPlayer
            } else {
                // Fallback to AVPlayer if AVAudioPlayer cannot prepare a custom container
                let item = AVPlayerItem(url: audioURL)
                let fallback = AVPlayer(playerItem: item)
                fallback.volume = 1.0
                self.avPlayer = fallback
                self.avEndObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: item,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleSurahFinished(successfully: true)
                    }
                }
            }

            self.loadedSurahId = surahId
            self.loadedReciterId = targetReciter
            self.currentTimestamps = dataStore.timestamps(reciterId: targetReciter, surahId: surahId)
            appState.isLoadingAudio = false
            appState.loadingStatusText = nil
        }

        seekToAyah(ayah, startPlaying: true)
    }

    func jumpToAyah(_ ayah: Int) {
        if loadedSurahId != appState.currentSurahId || loadedReciterId != appState.currentReciterId || !hasActivePlayer {
            play(surahId: appState.currentSurahId, ayah: ayah, reciterId: appState.currentReciterId)
            return
        }
        seekToAyah(ayah, startPlaying: true)
    }

    func selectSurah(_ surahId: Int) {
        let shouldPlay = appState.isPlaying
        appState.currentSurahId = surahId
        appState.currentAyah = 1
        appState.loadingStatusText = nil
        loadedSurahId = nil
        if shouldPlay {
            play(surahId: surahId, ayah: 1, reciterId: appState.currentReciterId)
        } else {
            stopAndClearPlayer()
            currentTimestamps = dataStore.timestamps(reciterId: appState.currentReciterId, surahId: surahId)
            updateNowPlayingInfo()
        }
    }

    func selectReciter(_ reciterId: String) {
        let wasPlaying = appState.isPlaying
        var targetSurah = appState.currentSurahId
        var targetAyah = appState.currentAyah

        // If switching to a custom reciter that only has specific surahs imported, jump to its first available surah
        if dataStore.audioURL(reciterId: reciterId, surahId: targetSurah) == nil,
           let firstAvailable = dataStore.firstAvailableSurah(reciterId: reciterId) {
            targetSurah = firstAvailable
            targetAyah = 1
            appState.currentSurahId = firstAvailable
            appState.currentAyah = 1
        }

        appState.currentReciterId = reciterId
        appState.loadingStatusText = nil
        loadedReciterId = nil
        if wasPlaying {
            play(surahId: targetSurah, ayah: targetAyah, reciterId: reciterId)
        } else {
            stopAndClearPlayer()
            currentTimestamps = dataStore.timestamps(reciterId: reciterId, surahId: targetSurah)
            updateNowPlayingInfo()
        }
    }

    func pause() {
        audioPlayer?.pause()
        avPlayer?.pause()
        appState.isPlaying = false
        stopProgressTimer()
        updateNowPlayingInfo()
    }

    func resume() {
        guard hasActivePlayer else {
            play(surahId: appState.currentSurahId, ayah: appState.currentAyah, reciterId: appState.currentReciterId)
            return
        }
        var started = false
        if let audioPlayer {
            started = audioPlayer.play()
        } else if let avPlayer {
            avPlayer.play()
            started = true
        }
        if started {
            appState.isPlaying = true
            startProgressTimer()
        } else {
            appState.isPlaying = false
            appState.loadingStatusText = "Unable to start audio playback."
        }
        updateNowPlayingInfo()
    }

    func nextAyah() {
        let maxAyah = dataStore.chapter(for: appState.currentSurahId)?.versesCount ?? 1
        if appState.currentAyah < maxAyah {
            jumpToAyah(appState.currentAyah + 1)
        } else if appState.currentSurahId < 114 {
            play(surahId: appState.currentSurahId + 1, ayah: 1, reciterId: appState.currentReciterId)
        }
    }

    func previousAyah() {
        if appState.currentAyah > 1 {
            jumpToAyah(appState.currentAyah - 1)
        } else if appState.currentSurahId > 1 {
            let prevSurah = appState.currentSurahId - 1
            let lastAyah = dataStore.chapter(for: prevSurah)?.versesCount ?? 1
            play(surahId: prevSurah, ayah: lastAyah, reciterId: appState.currentReciterId)
        }
    }

    // MARK: - AVAudioPlayerDelegate
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.handleSurahFinished(successfully: flag)
        }
    }

    private func handleSurahFinished(successfully flag: Bool) {
        stopProgressTimer()
        guard flag else {
            appState.isPlaying = false
            return
        }
        if appState.currentSurahId < 114 {
            play(
                surahId: appState.currentSurahId + 1,
                ayah: 1,
                reciterId: appState.currentReciterId
            )
        } else {
            appState.isPlaying = false
            updateNowPlayingInfo()
        }
    }

    // MARK: - Private Seek & Timestamp Tracking
    private func seekToAyah(_ ayah: Int, startPlaying: Bool) {
        appState.currentAyah = ayah
        let targetSeconds: Double
        if let ts = currentTimestamps.first(where: { $0.ayah == ayah }) {
            targetSeconds = max(0, Double(ts.startMs) / 1000.0)
        } else {
            targetSeconds = 0
        }

        if let audioPlayer {
            audioPlayer.currentTime = targetSeconds
        } else if let avPlayer {
            let cm = CMTime(seconds: targetSeconds, preferredTimescale: 1000)
            avPlayer.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        }

        if startPlaying {
            var started = false
            if let audioPlayer {
                started = audioPlayer.play()
            } else if let avPlayer {
                avPlayer.play()
                started = true
            }
            if started {
                appState.isPlaying = true
                appState.loadingStatusText = nil
                startProgressTimer()
            } else {
                appState.isPlaying = false
                appState.loadingStatusText = "Unable to start audio playback."
            }
        }
        updatePlaybackMetrics()
        updateNowPlayingInfo()
    }

    private func currentPlaybackSeconds() -> Double {
        if let audioPlayer { return audioPlayer.currentTime }
        if let avPlayer { return CMTimeGetSeconds(avPlayer.currentTime()) }
        return 0
    }

    private func playbackDurationSeconds() -> Double {
        if let audioPlayer { return audioPlayer.duration }
        if let item = avPlayer?.currentItem {
            let secs = CMTimeGetSeconds(item.duration)
            return secs.isFinite ? secs : 0
        }
        return 0
    }

    private func startProgressTimer() {
        stopProgressTimer()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.syncCurrentAyahWithPlayback()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        progressTimer = timer
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func stopAndClearPlayer() {
        stopProgressTimer()
        audioPlayer?.stop()
        audioPlayer = nil
        avPlayer?.pause()
        avPlayer = nil
        if let avEndObserver {
            NotificationCenter.default.removeObserver(avEndObserver)
            self.avEndObserver = nil
        }
        loadedSurahId = nil
        loadedReciterId = nil
        appState.isPlaying = false
        appState.playbackProgress = 0
        appState.currentTimeFormatted = "0:00"
        appState.totalTimeFormatted = "0:00"
    }

    private func updatePlaybackMetrics() {
        let cur = max(0, currentPlaybackSeconds())
        let dur = max(0, playbackDurationSeconds())
        appState.playbackProgress = dur > 0 ? min(1, cur / dur) : 0
        appState.currentTimeFormatted = Self.formatTime(cur)
        appState.totalTimeFormatted = Self.formatTime(dur)
    }

    private static func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    private func syncCurrentAyahWithPlayback() {
        guard isCurrentlyPlaying else { return }
        updatePlaybackMetrics()
        guard !currentTimestamps.isEmpty else { return }
        let currentMs = Int(currentPlaybackSeconds() * 1000.0)

        var low = 0
        var high = currentTimestamps.count - 1
        var matchedAyah: Int?

        while low <= high {
            let mid = (low + high) / 2
            let item = currentTimestamps[mid]
            if currentMs < item.startMs {
                high = mid - 1
            } else if currentMs >= item.endMs {
                low = mid + 1
            } else {
                matchedAyah = item.ayah
                break
            }
        }

        if let matchedAyah, matchedAyah != appState.currentAyah {
            appState.currentAyah = matchedAyah
            updateNowPlayingInfo()
        }
    }

    // MARK: - macOS Media Keys (MPRemoteCommandCenter & MPNowPlayingInfoCenter)
    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextAyah() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousAyah() }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        let chapter = dataStore.chapter(for: appState.currentSurahId)
        let surahName = chapter?.nameSimple ?? "Surah \(appState.currentSurahId)"
        let reciterName = dataStore.reciters.first(where: { $0.id == appState.currentReciterId })?.name ?? "Abu Bakr al-Shatri"

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: "\(surahName) · Ayah \(appState.currentAyah)",
            MPMediaItemPropertyArtist: reciterName,
            MPMediaItemPropertyAlbumTitle: "Notch Quran",
            MPNowPlayingInfoPropertyPlaybackRate: appState.isPlaying ? 1.0 : 0.0
        ]

        let duration = playbackDurationSeconds()
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentPlaybackSeconds()
        }

        if let iconImage = NSApp.applicationIconImage {
            let artwork = MPMediaItemArtwork(boundsSize: iconImage.size) { _ in iconImage }
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
