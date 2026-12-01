import SwiftUI

enum ActiveSelectorDropdown: Equatable {
    case none
    case surah
    case ayah
    case reciter
}

/// Clean Lantern-inspired left control column:
/// Alive Storm Green Surah card (with geometric logo motif + directional lighting),
/// borderless inline Reciter selector, Play/Pause pill + compact Ayah number selector,
/// and playback progress bar.
struct LeftControlColumnView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var dataStore: QuranDataStore
    @ObservedObject var audioPlayer: AudioPlayerManager
    @Binding var activeDropdown: ActiveSelectorDropdown
    let isCompact: Bool

    var body: some View {
        let chapter = dataStore.chapter(for: appState.currentSurahId)
        let verseCount = chapter?.versesCount ?? 7

        VStack(alignment: .leading, spacing: isCompact ? 11 : 14) {
            // Hero Storm Green Surah Card (directional sheen + geometric logo watermark)
            Button {
                SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                activeDropdown = (activeDropdown == .surah) ? .none : .surah
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: isCompact ? 18 : 22, style: .continuous)
                        .fill(Theme.stormGreenAliveGradient)

                    // Subtle geometric 8-point star motif echoing your app logo
                    ZStack {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1.5)
                            .frame(width: isCompact ? 76 : 96, height: isCompact ? 76 : 96)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1.5)
                            .frame(width: isCompact ? 76 : 96, height: isCompact ? 76 : 96)
                            .rotationEffect(.degrees(45))
                    }

                    VStack(spacing: isCompact ? 6 : 8) {
                        Text(String(format: "SURAH %02d", appState.currentSurahId))
                            .font(Theme.font(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                            .foregroundStyle(Theme.primaryText.opacity(0.75))
                            .tracking(1.1)

                        HStack(spacing: 4) {
                            Text(appState.currentChapterName)
                                .font(Theme.font(size: isCompact ? 16 : 19, weight: .semibold))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.down")
                                .font(.system(size: isCompact ? 10 : 11, weight: .semibold))
                                .foregroundStyle(Theme.primaryText.opacity(0.85))
                        }

                        Rectangle()
                            .fill(Theme.primaryText.opacity(0.24))
                            .frame(width: 24, height: 1)

                        Text("\(verseCount) verses")
                            .font(Theme.font(size: isCompact ? 11 : 12, weight: .regular))
                            .foregroundStyle(Theme.primaryText.opacity(0.80))
                    }
                    .padding(.horizontal, 12)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: isCompact ? 18 : 22, style: .continuous)
                        .stroke(activeDropdown == .surah ? Theme.primaryText.opacity(0.5) : Theme.rimHighlight, lineWidth: 1)
                )
                .frame(maxWidth: .infinity)
                .frame(height: isCompact ? 156 : 192)
                .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 5)
            }
            .buttonStyle(TactilePressStyle())

            // Borderless inline Reciter selector (matches Lantern screenshot)
            Button {
                SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                activeDropdown = (activeDropdown == .reciter) ? .none : .reciter
            } label: {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Image(systemName: "waveform")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                    Text(currentReciterName)
                        .font(Theme.font(size: isCompact ? 11.5 : 12.5, weight: .regular))
                        .foregroundStyle(activeDropdown == .reciter ? Theme.primaryText : Theme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Play / Pause pill + Compact Ayah Number selector side by side
            HStack(spacing: 8) {
                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    activeDropdown = .none
                    audioPlayer.togglePlayPause()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: appState.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: isCompact ? 11 : 12, weight: .semibold))
                        Text(appState.isPlaying ? "Pause" : "Play")
                            .font(Theme.font(size: isCompact ? 12.5 : 13.5, weight: .semibold))
                    }
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: isCompact ? 34 : 38)
                    .background(Theme.stormGreenPillGradient)
                    .clipShape(Capsule(style: .continuous))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(Theme.rimHighlight, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 6, x: 0, y: 3)
                }
                .buttonStyle(TactilePressStyle())
                .help(appState.isPlaying ? "Pause" : "Play")

                // Compact Ayah number pill (keeps quick numeric jump without extra box clutter)
                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    activeDropdown = (activeDropdown == .ayah) ? .none : .ayah
                } label: {
                    HStack(spacing: 3) {
                        Text("\(appState.currentAyah)")
                            .font(Theme.font(size: isCompact ? 12 : 13, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.horizontal, 10)
                    .frame(minWidth: isCompact ? 50 : 56, minHeight: isCompact ? 34 : 38, maxHeight: isCompact ? 34 : 38)
                    .background(activeDropdown == .ayah ? Theme.stormGreen : Theme.surfaceControl)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Theme.rimSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(TactilePressStyle())
                .help("Jump to Ayah")
            }

            // Playback progress bar & elapsed/total duration
            VStack(spacing: 4) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Theme.surfaceControl)
                            .frame(height: 3.5)
                        Capsule(style: .continuous)
                            .fill(Theme.stormGreenLight)
                            .frame(width: max(4, geo.size.width * CGFloat(appState.playbackProgress)), height: 3.5)
                    }
                }
                .frame(height: 4)

                HStack {
                    Text(appState.currentTimeFormatted)
                    Spacer()
                    Text(appState.totalTimeFormatted)
                }
                .font(Theme.font(size: 9.5, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            }

            Spacer(minLength: 0)
        }
    }

    private var currentReciterName: String {
        dataStore.reciters.first(where: { $0.id == appState.currentReciterId })?.name ?? "Abu Bakr al-Shatri"
    }
}

/// Inline searchable dropdown rendered inside the reader ZStack so keyboard input and
/// notch hover geometry stay 100% deterministic without external popover window conflicts.
struct SelectorDropdownOverlay: View {
    @ObservedObject var appState: AppState
    @ObservedObject var dataStore: QuranDataStore
    @ObservedObject var audioPlayer: AudioPlayerManager
    @Binding var activeDropdown: ActiveSelectorDropdown
    let isCompact: Bool

    @State private var searchQuery = ""
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if activeDropdown == .ayah {
                HStack(spacing: 6) {
                    Text("Ayah")
                        .font(Theme.font(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    TextField("#", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(Theme.font(size: 12, weight: .regular))
                        .foregroundStyle(Theme.primaryText)
                        .focused($isSearchFocused)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                Divider()
                    .background(Theme.hairlineBorder)
            } else if activeDropdown == .surah {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                    TextField("Search 18 or Kahf...", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(Theme.font(size: 12, weight: .regular))
                        .foregroundStyle(Theme.primaryText)
                        .focused($isSearchFocused)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                Divider()
                    .background(Theme.hairlineBorder)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    switch activeDropdown {
                    case .surah:
                        ForEach(filteredChapters) { chapter in
                            surahRow(chapter)
                        }
                    case .ayah:
                        ForEach(filteredAyahs, id: \.self) { ayah in
                            ayahRow(ayah)
                        }
                    case .reciter:
                        ForEach(dataStore.reciters) { reciter in
                            reciterRow(reciter)
                        }
                    case .none:
                        EmptyView()
                    }
                }
                .padding(6)
            }
        }
        .frame(width: dropdownWidth, height: dropdownHeight)
        .background(Theme.surfaceElevated)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.rimHighlight, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.75), radius: 16, x: 0, y: 8)
        .onAppear {
            searchQuery = ""
            if activeDropdown != .reciter {
                NSApp.activate(ignoringOtherApps: false)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    isSearchFocused = true
                }
            }
        }
        .onChange(of: activeDropdown) { _, newValue in
            searchQuery = ""
            if newValue == .surah || newValue == .ayah {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    isSearchFocused = true
                }
            }
        }
    }

    private var dropdownWidth: CGFloat {
        switch activeDropdown {
        case .surah: return isCompact ? 276 : 300
        case .ayah: return 124
        case .reciter: return isCompact ? 228 : 250
        case .none: return 120
        }
    }

    private var dropdownHeight: CGFloat {
        switch activeDropdown {
        case .surah: return isCompact ? 260 : 310
        case .ayah: return isCompact ? 226 : 260
        case .reciter: return min(200, CGFloat(max(1, dataStore.reciters.count)) * 34 + 14)
        case .none: return 0
        }
    }

    private var filteredChapters: [Chapter] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return dataStore.chapters }
        return dataStore.chapters.filter { ch in
            String(ch.id) == q
                || String(ch.id).contains(q)
                || ch.nameSimple.lowercased().contains(q)
                || ch.translatedName.lowercased().contains(q)
        }
    }

    private var filteredAyahs: [Int] {
        let count = dataStore.chapter(for: appState.currentSurahId)?.versesCount ?? 1
        let all = Array(1...max(1, count))
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter { String($0).contains(q) }
    }

    private func surahRow(_ chapter: Chapter) -> some View {
        let isSelected = chapter.id == appState.currentSurahId
        return Button {
            SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
            audioPlayer.selectSurah(chapter.id)
            activeDropdown = .none
        } label: {
            HStack(spacing: 8) {
                Text("\(chapter.id)")
                    .font(Theme.font(size: 11.5, weight: .semibold))
                    .foregroundStyle(isSelected ? Theme.primaryText : Theme.secondaryText)
                    .frame(width: 24, alignment: .trailing)
                VStack(alignment: .leading, spacing: 1) {
                    Text(chapter.nameSimple)
                        .font(Theme.font(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                    if !chapter.translatedName.isEmpty {
                        Text(chapter.translatedName)
                            .font(Theme.font(size: 10.5, weight: .regular))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer()
                Text("\(chapter.versesCount)")
                    .font(Theme.font(size: 10.5, weight: .regular))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(isSelected ? Theme.stormGreen : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Numeric-only option rows ("1", "2", ... "23", "24", "25") under the "Ayah" heading.
    private func ayahRow(_ ayah: Int) -> some View {
        let isSelected = ayah == appState.currentAyah
        return Button {
            SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
            audioPlayer.jumpToAyah(ayah)
            activeDropdown = .none
        } label: {
            HStack {
                Text("\(ayah)")
                    .font(Theme.font(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(isSelected ? Theme.stormGreen : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reciterRow(_ reciter: Reciter) -> some View {
        let isSelected = reciter.id == appState.currentReciterId
        return Button {
            SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
            audioPlayer.selectReciter(reciter.id)
            activeDropdown = .none
        } label: {
            HStack {
                Text(reciter.name)
                    .font(Theme.font(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(isSelected ? Theme.stormGreen : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
