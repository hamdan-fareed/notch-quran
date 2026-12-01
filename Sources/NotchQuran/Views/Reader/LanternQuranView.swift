import SwiftUI

/// Clean Lantern-inspired Quran interface shared between the Notch drawer
/// and the expandable macOS desktop window (Quran-only, unboxed verse list, alive Storm Green card).
struct LanternQuranView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var dataStore: QuranDataStore
    @ObservedObject var audioPlayer: AudioPlayerManager

    let isExpandedWindow: Bool
    var onExpandOrCollapseWindow: (() -> Void)?

    @State private var activeDropdown: ActiveSelectorDropdown = .none

    private var outerPadding: CGFloat {
        isExpandedWindow ? 24 : 20
    }

    private var leftColumnWidth: CGFloat {
        isExpandedWindow ? 216 : 184
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                if isExpandedWindow {
                    expandedWindowTopBar
                } else if !appState.isShowingSettings {
                    notchTopHeaderBar
                }

                if appState.isShowingSettings {
                    settingsContainer
                } else {
                    readerSplitContainer
                }
            }

            // Dismiss backdrop + inline searchable dropdown overlay
            if activeDropdown != .none && !appState.isShowingSettings {
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        activeDropdown = .none
                    }

                SelectorDropdownOverlay(
                    appState: appState,
                    dataStore: dataStore,
                    audioPlayer: audioPlayer,
                    activeDropdown: $activeDropdown,
                    isCompact: !isExpandedWindow
                )
                .padding(.leading, dropdownLeadingOffset)
                .padding(.top, dropdownTopOffset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.cardCanvas)
        .onChange(of: appState.openTrigger) { _, newValue in
            if newValue == .none {
                activeDropdown = .none
                appState.isShowingSettings = false
            }
        }
    }

    // MARK: - Notch Drawer Slim Top Header (Quran pill centered, Settings + Expand flush right)
    private var notchTopHeaderBar: some View {
        HStack(spacing: 8) {
            // Balance spacer matching right-side buttons so Quran title pill centers cleanly
            Spacer()
                .frame(width: 56)

            Spacer()

            Text("Quran")
                .font(Theme.font(size: 12, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 18)
                .frame(height: 26)
                .background(Theme.surfaceControl)
                .clipShape(Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Theme.rimSubtle, lineWidth: 1)
                )

            Spacer()

            HStack(spacing: 6) {
                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    activeDropdown = .none
                    onExpandOrCollapseWindow?()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressStyle())
                .help("Expand to Desktop Window")

                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    activeDropdown = .none
                    appState.isShowingSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressStyle())
                .help("Settings")
            }
        }
        .padding(.horizontal, outerPadding)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }

    // MARK: - Native macOS Window Top Chrome (clears traffic lights cleanly)
    private var expandedWindowTopBar: some View {
        HStack(spacing: 10) {
            Spacer()
                .frame(width: 72)

            Spacer()

            Text("Quran")
                .font(Theme.font(size: 12, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 20)
                .frame(height: 26)
                .background(Theme.surfaceControl)
                .clipShape(Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Theme.rimSubtle, lineWidth: 1)
                )

            Spacer()

            Button {
                SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                activeDropdown = .none
                appState.isShowingSettings.toggle()
            } label: {
                Image(systemName: appState.isShowingSettings ? "book.closed" : "gearshape")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(appState.isShowingSettings ? Theme.primaryText : Theme.secondaryText)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TactilePressStyle())
            .help(appState.isShowingSettings ? "Back to Reader" : "Settings")

            Button {
                SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                activeDropdown = .none
                onExpandOrCollapseWindow?()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Notch")
                        .font(Theme.font(size: 11, weight: .semibold))
                }
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Theme.stormGreenPillGradient)
                .clipShape(Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Theme.rimHighlight, lineWidth: 1)
                )
            }
            .buttonStyle(TactilePressStyle())
            .help("Return to Notch")
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(Theme.cardCanvas)
    }

    // MARK: - Unboxed Left-Right Split Reader (Matches Screenshot)
    private var readerSplitContainer: some View {
        HStack(alignment: .top, spacing: isExpandedWindow ? 28 : 20) {
            // LEFT SIDE: Hero Surah card, Reciter row, Play pill + Ayah number, progress track
            LeftControlColumnView(
                appState: appState,
                dataStore: dataStore,
                audioPlayer: audioPlayer,
                activeDropdown: $activeDropdown,
                isCompact: !isExpandedWindow
            )
            .frame(width: leftColumnWidth)
            .frame(maxHeight: .infinity)

            // RIGHT SIDE: Verses flowing directly on dark canvas (no separate container box)
            VStack(alignment: .leading, spacing: 6) {
                if appState.isLoadingAudio || appState.loadingStatusText != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        if appState.isLoadingAudio {
                            WavyProgressIndicator(
                                progress: appState.loadingProgress,
                                statusText: appState.loadingStatusText,
                                height: 12,
                                lineWidth: 2.4
                            )
                        } else if let status = appState.loadingStatusText {
                            Text(status)
                                .font(Theme.font(size: 10.5, weight: .medium))
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                        }
                    }
                }

                VerseListView(
                    verses: dataStore.verses(for: appState.currentSurahId),
                    surahName: appState.currentChapterName,
                    surahId: appState.currentSurahId,
                    currentAyah: appState.currentAyah,
                    soundEnabled: appState.soundEffectsEnabled,
                    isCompact: !isExpandedWindow,
                    onSelectAyah: { ayah in
                        activeDropdown = .none
                        audioPlayer.jumpToAyah(ayah)
                    }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, outerPadding)
        .padding(.top, isExpandedWindow ? 12 : 8)
        .padding(.bottom, outerPadding)
    }

    // MARK: - Settings Container
    private var settingsContainer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isExpandedWindow {
                HStack {
                    Text("Settings")
                        .font(Theme.font(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        appState.isShowingSettings = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                            .frame(width: 24, height: 24)
                            .background(Theme.stormGreenPillGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(Theme.rimHighlight, lineWidth: 1)
                            )
                    }
                    .buttonStyle(TactilePressStyle())
                    .help("Back to Reader")
                }
                .padding(.horizontal, outerPadding)
                .padding(.top, 14)
                .padding(.bottom, 10)

                Divider()
                    .background(Theme.hairlineBorder)
            }

            SettingsView(
                appState: appState,
                dataStore: dataStore,
                munajjamEngine: appState.munajjamEngine,
                horizontalPadding: outerPadding
            )
        }
    }

    private var dropdownLeadingOffset: CGFloat {
        outerPadding + leftColumnWidth + 12
    }

    private var dropdownTopOffset: CGFloat {
        let baseTop: CGFloat = isExpandedWindow ? 56 : 48
        switch activeDropdown {
        case .surah:
            return baseTop + 4
        case .reciter:
            return baseTop + (isExpandedWindow ? 120 : 90)
        case .ayah:
            return baseTop + (isExpandedWindow ? 130 : 100)
        case .none:
            return baseTop
        }
    }
}
