import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var dataStore: QuranDataStore
    @ObservedObject var munajjamEngine: MunajjamEngine
    @StateObject private var launchAtLogin = LaunchAtLoginManager()

    @State private var isRecordingShortcut = false
    @State private var shortcutMonitor: Any?

    @State private var customReciterName = ""
    @State private var singleSurahNumber = 1
    @State private var isDropTargeted = false
    @State private var showDetailedGuide = true
    @State private var renamingReciterId: String? = nil
    @State private var renameDraftText = ""
    @FocusState private var isRenameFocused: Bool

    let horizontalPadding: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                generalSection
                shortcutSection
                customRecitersSection
                appActionsSection
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 14)
        }
        .onDisappear {
            stopShortcutRecorder()
        }
    }

    // MARK: - General (Launch at Login + Subtle Click Sounds)
    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("General")

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch at Login")
                            .font(Theme.font(size: 13, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                        if let note = launchAtLogin.statusNote {
                            Text(note)
                                .font(Theme.font(size: 11, weight: .regular))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { launchAtLogin.isEnabled },
                            set: { newValue in
                                SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                                launchAtLogin.setEnabled(newValue)
                            }
                        )
                    )
                    .labelsHidden()
                    .tint(Theme.stormGreen)
                }
                .padding(12)

                Divider().background(Theme.hairlineBorder)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open on Notch Hover")
                            .font(Theme.font(size: 13, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                        Text("Expand when hovering over the notch. Turn off to open with \(appState.hotkeyBinding.displayLabel) only.")
                            .font(Theme.font(size: 11, weight: .regular))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    Toggle("", isOn: $appState.openOnHoverEnabled)
                        .labelsHidden()
                        .tint(Theme.stormGreen)
                }
                .padding(12)

                Divider().background(Theme.hairlineBorder)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Subtle UI Click Sounds")
                            .font(Theme.font(size: 13, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                        Text("Soft tactile feedback when navigating verses and controls.")
                            .font(Theme.font(size: 11, weight: .regular))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    Toggle("", isOn: $appState.soundEffectsEnabled)
                        .labelsHidden()
                        .tint(Theme.stormGreen)
                }
                .padding(12)
            }
            .background(Theme.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.rimSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Global Shortcut Recorder
    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Global Shortcut")

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Toggle Notch Drawer")
                        .font(Theme.font(size: 13, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                    Text("Keeps the drawer pinned open until pressed again or Esc.")
                        .font(Theme.font(size: 11, weight: .regular))
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer()

                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    if isRecordingShortcut {
                        stopShortcutRecorder()
                    } else {
                        startShortcutRecorder()
                    }
                } label: {
                    Text(isRecordingShortcut ? "Press keys..." : appState.hotkeyBinding.displayLabel)
                        .font(Theme.font(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(isRecordingShortcut ? Theme.stormGreen : Theme.surfaceControl)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Theme.rimSubtle, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                if appState.hotkeyBinding != .defaultBinding {
                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        stopShortcutRecorder()
                        appState.hotkeyBinding = .defaultBinding
                    } label: {
                        Text("Reset")
                            .font(Theme.font(size: 11, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Theme.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.rimSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Reciters & Custom Audio (Embedded Offline Munajjam + Detailed Guide)
    private var customRecitersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Reciters & Custom Audio")

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    TextField("Reciter name (e.g. Mishary Rashid)", text: $customReciterName)
                        .textFieldStyle(.plain)
                        .font(Theme.font(size: 13, weight: .regular))
                        .foregroundStyle(Theme.primaryText)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(Theme.surfaceControl)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Theme.rimSubtle, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    HStack(spacing: 4) {
                        Text("Surah")
                            .font(Theme.font(size: 11, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                        Stepper(value: $singleSurahNumber, in: 1...114) {
                            Text("\(singleSurahNumber)")
                                .font(Theme.font(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.primaryText)
                                .frame(width: 28, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 32)
                    .background(Theme.surfaceControl)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Theme.rimSubtle, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                // Drop zone for .mp3 / .m4a / folder (001.mp3-114.mp3) / .zip
                VStack(spacing: 6) {
                    Image(systemName: "waveform.badge.plus")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                    Text("Drop .mp3 / .m4a files, a folder, or any .zip (raw or pre-aligned)")
                        .font(Theme.font(size: 12, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                        .multilineTextAlignment(.center)
                    Text("Runs 100% offline via embedded Munajjam — no timestamps.json needed.")
                        .font(Theme.font(size: 11, weight: .regular))
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 10)
                .background(isDropTargeted ? Theme.stormGreen : Theme.surfaceControl)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isDropTargeted ? Theme.rimHighlight : Theme.rimSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    handleDroppedFiles(providers)
                    return true
                }

                HStack(spacing: 8) {
                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        pickAudioFilesOrFolder()
                    } label: {
                        Text("Select MP3 / Folder")
                            .font(Theme.font(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.primaryText)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Theme.stormGreen)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Theme.rimHighlight, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(munajjamEngine.isRunning)

                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        pickPrealignedZip()
                    } label: {
                        Text("Import .zip")
                            .font(Theme.font(size: 12, weight: .medium))
                            .foregroundStyle(Theme.primaryText)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Theme.surfaceControl)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Theme.rimSubtle, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(munajjamEngine.isRunning)

                    Spacer()

                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        openCustomRecitersFolder()
                    } label: {
                        Text("Open Folder")
                            .font(Theme.font(size: 11, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }

                if munajjamEngine.isRunning {
                    WavyProgressIndicator(
                        progress: munajjamEngine.progress,
                        statusText: munajjamEngine.statusText ?? "Computing ayah timestamps..."
                    )
                    .padding(.top, 4)
                } else if let status = munajjamEngine.statusText {
                    Text(status)
                        .font(Theme.font(size: 11, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                }

                if let err = munajjamEngine.lastError {
                    Text(err)
                        .font(Theme.font(size: 11, weight: .regular))
                        .foregroundStyle(Theme.secondaryText)
                }

                // Installed Reciters List
                VStack(spacing: 0) {
                    ForEach(dataStore.reciters) { reciter in
                        HStack(spacing: 8) {
                            if renamingReciterId == reciter.id {
                                TextField("Reciter name", text: $renameDraftText)
                                    .textFieldStyle(.plain)
                                    .font(Theme.font(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.primaryText)
                                    .padding(.horizontal, 8)
                                    .frame(height: 26)
                                    .background(Theme.surfaceControl)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Theme.rimHighlight, lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .focused($isRenameFocused)
                                    .onSubmit {
                                        commitRename(for: reciter.id)
                                    }

                                Button {
                                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                                    commitRename(for: reciter.id)
                                } label: {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Theme.primaryText)
                                        .frame(width: 24, height: 24)
                                        .background(Theme.stormGreen)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help("Save name")

                                Button {
                                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                                    cancelRename()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(Theme.secondaryText)
                                        .frame(width: 22, height: 24)
                                }
                                .buttonStyle(.plain)
                                .help("Cancel")
                            } else {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(reciter.name)
                                        .font(Theme.font(size: 12, weight: .medium))
                                        .foregroundStyle(Theme.primaryText)
                                    Text(reciter.isBuiltIn ? "Built-in · Offline 114 Surahs" : "Custom Offline Reciter · Double-click to rename")
                                        .font(Theme.font(size: 10, weight: .regular))
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) {
                                    guard !reciter.isBuiltIn else { return }
                                    beginRename(for: reciter)
                                }

                                if !reciter.isBuiltIn {
                                    Button {
                                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                                        beginRename(for: reciter)
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Theme.secondaryText)
                                            .frame(width: 22, height: 22)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Rename reciter")

                                    Button {
                                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                                        munajjamEngine.deleteCustomReciter(id: reciter.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Theme.secondaryText)
                                            .frame(width: 22, height: 22)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Delete reciter")
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        if reciter.id != dataStore.reciters.last?.id {
                            Divider().background(Theme.hairlineBorder)
                        }
                    }
                }
                .background(Theme.background)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.rimSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                // Detailed Custom Audio & Munajjam Guide
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                        showDetailedGuide.toggle()
                    } label: {
                        HStack {
                            Text("Detailed Guide: Uploading Custom Audio")
                                .font(Theme.font(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.primaryText)
                            Spacer()
                            Image(systemName: showDetailedGuide ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .buttonStyle(.plain)

                    if showDetailedGuide {
                        VStack(alignment: .leading, spacing: 8) {
                            guideStep(
                                "Step 1 · Name Your Reciter",
                                "Type the reciter's display name in the field above (for example: Mishary Rashid al-Afasy). If importing multiple files for the same reciter later, reuse the exact same name so they merge into one reciter."
                            )
                            guideStep(
                                "Step 2A · Single Surah Audio (.mp3, .m4a, .wav)",
                                "Set the Surah stepper (1–114) to match the surah in your audio file, then drag-and-drop the file onto the drop zone (or click Select MP3 / Folder). If your filename starts with the surah number (like 018.mp3 or 18_Kahf.m4a), Notch Quran detects the surah automatically."
                            )
                            guideStep(
                                "Step 2B · Full Quran Folder or .zip (e.g. Quran Central)",
                                "Drop or select a folder or .zip archive containing surah MP3/M4A files (001.mp3–114.mp3, reciter_018.mp3, etc.). You do NOT need timestamps.json—Notch Quran extracts the archive and aligns every surah automatically offline."
                            )
                            guideStep(
                                "Step 3 · What Happens During Alignment",
                                "Notch Quran runs the embedded offline Munajjam + Whisper Arabic model locally on your Mac (zero internet required). The wavy Storm Green progress bar shows real-time transcription, pause detection, and drift-corrected ayah alignment. Once complete, audio is stored as compact .m4a alongside timestamps.json in ~/Library/Application Support/Notch Quran/CustomReciters/ so each file only needs to be aligned once."
                            )
                            guideStep(
                                "Step 2C · Optional Pre-Aligned .zip Pack (Instant)",
                                "If a .zip already includes timestamps.json alongside audio/, Notch Quran skips alignment and imports it instantly."
                            )
                        }
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.background)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.rimSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(12)
            .background(Theme.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.rimSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - App Actions (Quit App)
    private var appActionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Application")

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notch Quran")
                        .font(Theme.font(size: 13, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                    Text("Quit the background notch player and remove it from the menu bar.")
                        .font(Theme.font(size: 11, weight: .regular))
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer()

                Button {
                    SoundEffects.playClick(enabled: appState.soundEffectsEnabled)
                    NSApp.terminate(nil)
                } label: {
                    Text("Quit App")
                        .font(Theme.font(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Theme.surfaceControl)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Theme.rimHighlight, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Theme.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.rimSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(Theme.font(size: 12, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
    }

    private func guideStep(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.font(size: 11, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text(detail)
                .font(Theme.font(size: 10.5, weight: .regular))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)
        }
    }

    // MARK: - Reciter Rename Helpers
    private func beginRename(for reciter: Reciter) {
        renamingReciterId = reciter.id
        renameDraftText = reciter.name
        NSApp.activate(ignoringOtherApps: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            isRenameFocused = true
        }
    }

    private func commitRename(for reciterId: String) {
        munajjamEngine.renameCustomReciter(id: reciterId, newName: renameDraftText)
        renamingReciterId = nil
        renameDraftText = ""
        isRenameFocused = false
    }

    private func cancelRename() {
        renamingReciterId = nil
        renameDraftText = ""
        isRenameFocused = false
    }

    // MARK: - Shortcut Recording
    private func startShortcutRecorder() {
        isRecordingShortcut = true
        shortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stopShortcutRecorder()
                return nil
            }
            let mods = GlobalHotkeyManager.carbonModifiers(from: event.modifierFlags)
            guard mods != 0 else { return nil }
            let keyCode = UInt32(event.keyCode)
            let label = GlobalHotkeyManager.displayString(keyCode: keyCode, carbonModifiers: mods)
            appState.hotkeyBinding = HotkeyBinding(keyCode: keyCode, carbonModifiers: mods, displayLabel: label)
            stopShortcutRecorder()
            return nil
        }
    }

    private func stopShortcutRecorder() {
        isRecordingShortcut = false
        if let shortcutMonitor {
            NSEvent.removeMonitor(shortcutMonitor)
            self.shortcutMonitor = nil
        }
    }

    // MARK: - File Pickers & Drop Handling
    private func openCustomRecitersFolder() {
        let dir = dataStore.customRecitersRootURL
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    private func pickAudioFilesOrFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.mp3, .mpeg4Audio, .wav, .zip, .folder]
        panel.prompt = "Align & Import"
        if panel.runModal() == .OK {
            let name = customReciterName.isEmpty ? "Custom Reciter" : customReciterName
            munajjamEngine.importRawAudio(urls: panel.urls, reciterName: name, singleSurahId: singleSurahNumber)
        }
    }

    private func pickPrealignedZip() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip]
        panel.prompt = "Import & Align"
        if panel.runModal() == .OK, let url = panel.url {
            munajjamEngine.importZipArchive(zipURL: url, reciterName: customReciterName, singleSurahId: singleSurahNumber)
        }
    }

    private func handleDroppedFiles(_ providers: [NSItemProvider]) {
        var collected: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        collected.append(url)
                    } else if let url = item as? URL {
                        collected.append(url)
                    }
                }
            }
        }
        group.notify(queue: .main) {
            guard !collected.isEmpty else { return }
            if collected.count == 1, let first = collected.first, first.pathExtension.lowercased() == "zip" {
                munajjamEngine.importZipArchive(zipURL: first, reciterName: customReciterName, singleSurahId: singleSurahNumber)
            } else {
                let name = customReciterName.isEmpty ? "Custom Reciter" : customReciterName
                munajjamEngine.importRawAudio(urls: collected, reciterName: name, singleSurahId: singleSurahNumber)
            }
        }
    }
}
