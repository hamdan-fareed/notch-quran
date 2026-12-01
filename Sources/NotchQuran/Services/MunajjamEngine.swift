import Foundation

struct MunajjamProgressEvent: Decodable {
    let stage: String?
    let surah: Int?
    let progress: Double?
    let message: String?
    let error: String?
}

@MainActor
final class MunajjamEngine: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var progress: Double? = nil
    @Published var statusText: String? = nil
    @Published var lastError: String? = nil

    private unowned let appState: AppState
    private unowned let dataStore: QuranDataStore
    private var activeProcess: Process?

    init(appState: AppState, dataStore: QuranDataStore) {
        self.appState = appState
        self.dataStore = dataStore
    }

    /// Locate the embedded MunajjamEngine directory inside Notch Quran.app/Contents/Resources/MunajjamEngine
    /// (with fallback to local development build/MunajjamEngine for swift run testing).
    func locateEngineDirectory() -> URL? {
        var candidates: [URL] = []
        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent("MunajjamEngine", isDirectory: true))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent("build/MunajjamEngine", isDirectory: true))

        for dir in candidates {
            let cli = dir.appendingPathComponent("munajjam-cli")
            if FileManager.default.isExecutableFile(atPath: cli.path) {
                return dir
            }
        }
        return nil
    }

    /// Import raw `.mp3` / `.m4a` / `.wav` file(s) or a folder (including nested folders) and compute
    /// ayah start/end timestamps locally offline via the embedded Munajjam engine.
    func importRawAudio(urls: [URL], reciterName: String, singleSurahId: Int) {
        guard !isRunning else { return }

        // If a single .zip was chosen through the general picker, route to importZipArchive
        if urls.count == 1, let only = urls.first, only.pathExtension.lowercased() == "zip" {
            importZipArchive(zipURL: only, reciterName: reciterName, singleSurahId: singleSurahId)
            return
        }

        let cleanName = reciterName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            lastError = "Please enter a reciter name."
            return
        }

        let tasks = Self.resolveAudioTasks(from: urls, singleSurahId: singleSurahId)
        guard !tasks.isEmpty else {
            lastError = "No valid .mp3, .m4a, or .wav files found with surah numbers (e.g. 001.mp3–114.mp3)."
            return
        }

        guard let engineDir = locateEngineDirectory() else {
            lastError = "Embedded MunajjamEngine not found in app bundle. Build via scripts/build_munajjam_sidecar.sh."
            return
        }

        let reciterId = sanitizeReciterId(cleanName)
        let reciterDir = dataStore.customRecitersRootURL.appendingPathComponent(reciterId, isDirectory: true)
        let audioDir = reciterDir.appendingPathComponent("audio", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
            let meta = CustomReciterMetadata(id: reciterId, name: cleanName)
            try JSONEncoder().encode(meta).write(to: reciterDir.appendingPathComponent("reciter.json"))
        } catch {
            lastError = "Failed to prepare reciter folder: \(error.localizedDescription)"
            return
        }

        isRunning = true
        lastError = nil
        progress = nil
        statusText = "Starting offline Munajjam alignment..."
        appState.isLoadingAudio = true
        appState.loadingProgress = nil
        appState.loadingStatusText = statusText

        Task.detached(priority: .userInitiated) {
            do {
                try await self.runMunajjamQueue(
                    tasks: tasks,
                    engineDir: engineDir,
                    reciterDir: reciterDir,
                    audioDir: audioDir,
                    reciterId: reciterId
                )
                await MainActor.run {
                    self.isRunning = false
                    self.progress = nil
                    self.statusText = "Aligned \(tasks.count) surah(s) for \(cleanName)."
                    self.appState.isLoadingAudio = false
                    self.appState.loadingProgress = nil
                    self.appState.loadingStatusText = nil
                    self.dataStore.reloadReciters()
                    self.appState.currentReciterId = reciterId
                }
            } catch {
                if !FileManager.default.fileExists(atPath: reciterDir.appendingPathComponent("timestamps.json").path) {
                    try? FileManager.default.removeItem(at: reciterDir)
                }
                await MainActor.run {
                    self.isRunning = false
                    self.progress = nil
                    self.statusText = nil
                    self.lastError = error.localizedDescription
                    self.appState.isLoadingAudio = false
                    self.appState.loadingProgress = nil
                    self.appState.loadingStatusText = nil
                }
            }
        }
    }

    /// Import ANY `.zip` archive:
    /// - If `timestamps.json` is present inside, imports instantly as a pre-aligned pack.
    /// - Otherwise (e.g. a raw MP3 `.zip` from Quran Central), extracts the audio files and
    ///   automatically runs the embedded offline Munajjam aligner across all surahs inside.
    func importZipArchive(zipURL: URL, reciterName: String, singleSurahId: Int = 1) {
        guard !isRunning else { return }
        let fallbackName = zipURL.deletingPathExtension().lastPathComponent
        let cleanName = reciterName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallbackName
            : reciterName.trimmingCharacters(in: .whitespacesAndNewlines)

        let reciterId = sanitizeReciterId(cleanName)
        let reciterDir = dataStore.customRecitersRootURL.appendingPathComponent(reciterId, isDirectory: true)
        let audioDir = reciterDir.appendingPathComponent("audio", isDirectory: true)
        let engineDir = locateEngineDirectory()

        isRunning = true
        lastError = nil
        progress = nil
        statusText = "Extracting \(zipURL.lastPathComponent)..."
        appState.isLoadingAudio = true
        appState.loadingProgress = nil
        appState.loadingStatusText = statusText

        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let staging = fm.temporaryDirectory.appendingPathComponent("nq_zip_\(UUID().uuidString)", isDirectory: true)
            do {
                try fm.createDirectory(at: staging, withIntermediateDirectories: true)
                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", zipURL.path, staging.path]
                try unzip.run()
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0 else {
                    throw NSError(domain: "MunajjamEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to extract zip archive."])
                }

                // Case A: Pre-aligned pack already containing timestamps.json
                if let tsURL = Self.findFile(named: "timestamps.json", inside: staging) {
                    let packRoot = tsURL.deletingLastPathComponent()
                    if fm.fileExists(atPath: reciterDir.path) {
                        try fm.removeItem(at: reciterDir)
                    }
                    try fm.createDirectory(at: reciterDir.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.moveItem(at: packRoot, to: reciterDir)

                    let meta = CustomReciterMetadata(id: reciterId, name: cleanName)
                    try JSONEncoder().encode(meta).write(to: reciterDir.appendingPathComponent("reciter.json"))
                    try? fm.removeItem(at: staging)

                    await MainActor.run {
                        self.isRunning = false
                        self.progress = nil
                        self.statusText = "Imported pre-aligned pack for \(cleanName)."
                        self.appState.isLoadingAudio = false
                        self.appState.loadingProgress = nil
                        self.appState.loadingStatusText = nil
                        self.dataStore.reloadReciters()
                        self.appState.currentReciterId = reciterId
                    }
                    return
                }

                // Case B: Raw audio .zip (e.g., Quran Central MP3 archive without timestamps.json)
                let tasks = Self.resolveAudioTasks(from: [staging], singleSurahId: singleSurahId)
                guard !tasks.isEmpty else {
                    throw NSError(
                        domain: "MunajjamEngine",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "No .mp3, .m4a, or .wav surah audio files found inside \(zipURL.lastPathComponent)."]
                    )
                }
                guard let engineDir else {
                    throw NSError(
                        domain: "MunajjamEngine",
                        code: 3,
                        userInfo: [NSLocalizedDescriptionKey: "Embedded MunajjamEngine not found in app bundle."]
                    )
                }

                try fm.createDirectory(at: audioDir, withIntermediateDirectories: true)
                let meta = CustomReciterMetadata(id: reciterId, name: cleanName)
                try JSONEncoder().encode(meta).write(to: reciterDir.appendingPathComponent("reciter.json"))

                await MainActor.run {
                    self.statusText = "Found \(tasks.count) surah(s) in zip · Starting offline alignment..."
                    self.appState.loadingStatusText = self.statusText
                }

                try await self.runMunajjamQueue(
                    tasks: tasks,
                    engineDir: engineDir,
                    reciterDir: reciterDir,
                    audioDir: audioDir,
                    reciterId: reciterId
                )

                try? fm.removeItem(at: staging)

                await MainActor.run {
                    self.isRunning = false
                    self.progress = nil
                    self.statusText = "Aligned \(tasks.count) surah(s) from zip for \(cleanName)."
                    self.appState.isLoadingAudio = false
                    self.appState.loadingProgress = nil
                    self.appState.loadingStatusText = nil
                    self.dataStore.reloadReciters()
                    self.appState.currentReciterId = reciterId
                }
            } catch {
                try? fm.removeItem(at: staging)
                if !fm.fileExists(atPath: reciterDir.appendingPathComponent("timestamps.json").path) {
                    try? fm.removeItem(at: reciterDir)
                }
                await MainActor.run {
                    self.isRunning = false
                    self.progress = nil
                    self.statusText = nil
                    self.lastError = error.localizedDescription
                    self.appState.isLoadingAudio = false
                    self.appState.loadingProgress = nil
                    self.appState.loadingStatusText = nil
                }
            }
        }
    }

    func renameCustomReciter(id: String, newName: String) {
        guard !QuranDataStore.builtInReciterIDs.contains(id) else { return }
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }

        let dir = dataStore.customRecitersRootURL.appendingPathComponent(id, isDirectory: true)
        let metaURL = dir.appendingPathComponent("reciter.json")
        let meta = CustomReciterMetadata(id: id, name: cleanName)
        if let data = try? JSONEncoder().encode(meta) {
            try? data.write(to: metaURL)
            dataStore.reloadReciters()
        }
    }

    func deleteCustomReciter(id: String) {
        guard !QuranDataStore.builtInReciterIDs.contains(id) else { return }
        let dir = dataStore.customRecitersRootURL.appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        if appState.currentReciterId == id {
            appState.currentReciterId = QuranDataStore.builtInReciterId
        }
        dataStore.reloadReciters()
    }

    // MARK: - Private Sidecar Runner
    private nonisolated func runMunajjamQueue(
        tasks: [(surahId: Int, fileURL: URL)],
        engineDir: URL,
        reciterDir: URL,
        audioDir: URL,
        reciterId: String
    ) async throws {
        let cliURL = engineDir.appendingPathComponent("munajjam-cli")
        let modelDir = engineDir.appendingPathComponent("models", isDirectory: true)
        let ffmpegURL = engineDir.appendingPathComponent("ffmpeg")
        let timestampsFile = reciterDir.appendingPathComponent("timestamps.json")

        var mergedTimestamps: [String: [AyahTimestamp]] = [:]
        if let existingData = try? Data(contentsOf: timestampsFile),
           let existing = try? JSONDecoder().decode([String: [AyahTimestamp]].self, from: existingData) {
            mergedTimestamps = existing
        }

        let total = Double(tasks.count)
        for (idx, item) in tasks.enumerated() {
            let padded = String(format: "%03d", item.surahId)
            let outAudio = audioDir.appendingPathComponent("\(padded).m4a")
            let outJson = reciterDir.appendingPathComponent("tmp_\(padded)_ts.json")

            // Skip already-aligned surah if non-empty audio + timestamps both exist
            let outSize = (try? FileManager.default.attributesOfItem(atPath: outAudio.path)[.size] as? NSNumber)?.int64Value ?? 0
            if outSize > 0,
               let existingTs = mergedTimestamps[String(item.surahId)],
               !existingTs.isEmpty {
                continue
            }

            await MainActor.run {
                let msg = "Computing ayah timestamps · Surah \(item.surahId) (\(idx + 1)/\(tasks.count))..."
                self.statusText = msg
                self.progress = Double(idx) / total
                self.appState.loadingStatusText = msg
                self.appState.loadingProgress = Double(idx) / total
            }

            try runSingleMunajjamProcess(
                cliURL: cliURL,
                modelDir: modelDir,
                ffmpegURL: ffmpegURL,
                audioInput: item.fileURL,
                surahId: item.surahId,
                audioOutput: outAudio,
                timestampsOutput: outJson,
                baseProgress: Double(idx) / total,
                sliceWeight: 1.0 / total
            )

            let tsData = try Data(contentsOf: outJson)
            let ayahList = try JSONDecoder().decode([AyahTimestamp].self, from: tsData)
            mergedTimestamps[String(item.surahId)] = ayahList
            try? FileManager.default.removeItem(at: outJson)

            let encodedAll = try JSONEncoder().encode(mergedTimestamps)
            try encodedAll.write(to: timestampsFile)

            await MainActor.run {
                self.dataStore.reloadReciters()
                if idx == 0 {
                    self.appState.currentReciterId = reciterId
                }
            }
        }
    }

    private nonisolated func runSingleMunajjamProcess(
        cliURL: URL,
        modelDir: URL,
        ffmpegURL: URL,
        audioInput: URL,
        surahId: Int,
        audioOutput: URL,
        timestampsOutput: URL,
        baseProgress: Double,
        sliceWeight: Double
    ) throws {
        let process = Process()
        process.executableURL = cliURL
        var args = [
            "--audio", audioInput.path,
            "--surah", String(surahId),
            "--model-dir", modelDir.path,
            "--out-audio", audioOutput.path,
            "--out-timestamps", timestampsOutput.path
        ]
        if FileManager.default.isExecutableFile(atPath: ffmpegURL.path) {
            args.append(contentsOf: ["--ffmpeg", ffmpegURL.path])
        }
        process.arguments = args

        var env = ProcessInfo.processInfo.environment
        env["HF_HUB_OFFLINE"] = "1"
        env["TRANSFORMERS_OFFLINE"] = "1"
        env["HF_DATASETS_OFFLINE"] = "1"
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let lineBuffer = LockedLineBuffer()

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            let lines = lineBuffer.appendAndDrainLines(chunk)
            for lineData in lines {
                if let event = try? JSONDecoder().decode(MunajjamProgressEvent.self, from: lineData) {
                    Task { @MainActor in
                        if let p = event.progress {
                            let overall = min(1.0, baseProgress + p * sliceWeight)
                            self.progress = overall
                            self.appState.loadingProgress = overall
                        }
                        if let msg = event.message, !msg.isEmpty {
                            self.statusText = msg
                            self.appState.loadingStatusText = msg
                        } else if let stage = event.stage {
                            let label = "\(stage.capitalized) · Surah \(surahId)..."
                            self.statusText = label
                            self.appState.loadingStatusText = label
                        }
                    }
                }
            }
        }

        try process.run()
        process.waitUntilExit()
        stdoutPipe.fileHandleForReading.readabilityHandler = nil

        if process.terminationStatus != 0 {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw NSError(
                domain: "MunajjamEngine",
                code: Int(process.terminationStatus),
                userInfo: [NSLocalizedDescriptionKey: errStr.isEmpty ? "Munajjam alignment failed (exit \(process.terminationStatus))." : errStr]
            )
        }
    }

    // MARK: - Helpers
    private nonisolated static func resolveAudioTasks(from urls: [URL], singleSurahId: Int) -> [(surahId: Int, fileURL: URL)] {
        let fm = FileManager.default
        let validExts: Set<String> = ["mp3", "m4a", "wav"]
        var files: [URL] = []

        for url in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let enumerator = fm.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let fileURL as URL in enumerator {
                        let name = fileURL.lastPathComponent
                        if fileURL.pathComponents.contains("__MACOSX") || name.hasPrefix("._") {
                            continue
                        }
                        if validExts.contains(fileURL.pathExtension.lowercased()) {
                            files.append(fileURL)
                        }
                    }
                }
            } else if validExts.contains(url.pathExtension.lowercased()) {
                files.append(url)
            }
        }

        if files.count == 1, let only = files.first {
            let parsed = parseSurahNumber(from: only) ?? singleSurahId
            return [(parsed, only)]
        }

        var bySurah: [Int: URL] = [:]
        for file in files {
            if let num = parseSurahNumber(from: file), (1...114).contains(num) {
                if bySurah[num] == nil {
                    bySurah[num] = file
                }
            }
        }
        return bySurah.keys.sorted().map { ($0, bySurah[$0]!) }
    }

    /// Parses surah numbers from common naming schemes:
    /// `001.mp3`, `018-Al-Kahf.mp3`, `mishary_018.mp3`, `QuranCentral-114.mp3`, `18.m4a`.
    private nonisolated static func parseSurahNumber(from url: URL) -> Int? {
        let stem = url.deletingPathExtension().lastPathComponent

        // 1. Leading digits (e.g. "001", "018_Al-Kahf")
        let leadingDigits = stem.prefix(while: { $0.isNumber })
        if !leadingDigits.isEmpty, let num = Int(leadingDigits), (1...114).contains(num) {
            return num
        }

        // 2. Digit groups separated by non-digits (preferring 3-digit padded 001-114 first)
        let digitGroups = stem
            .components(separatedBy: CharacterSet.decimalDigits.inverted)
            .filter { !$0.isEmpty }

        for group in digitGroups where group.count == 3 {
            if let num = Int(group), (1...114).contains(num) {
                return num
            }
        }
        for group in digitGroups {
            if let num = Int(group), (1...114).contains(num) {
                return num
            }
        }
        return nil
    }

    private func sanitizeReciterId(_ name: String) -> String {
        let lowered = name.lowercased()
        let allowed = lowered.map { ch -> Character in
            (ch.isLetter || ch.isNumber) ? ch : "_"
        }
        let collapsed = String(allowed).replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
        let trimmed = collapsed.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return trimmed.isEmpty ? "custom_\(Int(Date().timeIntervalSince1970))" : trimmed
    }

    private nonisolated static func findFile(named target: String, inside root: URL) -> URL? {
        let fm = FileManager.default
        let direct = root.appendingPathComponent(target)
        if fm.fileExists(atPath: direct.path) { return direct }
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator {
            if url.lastPathComponent == target {
                return url
            }
        }
        return nil
    }
}

private final class LockedLineBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()

    func appendAndDrainLines(_ chunk: Data) -> [Data] {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(chunk)
        var lines: [Data] = []
        while let nlRange = buffer.firstRange(of: Data([0x0A])) {
            let lineData = buffer.subdata(in: buffer.startIndex..<nlRange.lowerBound)
            buffer.removeSubrange(buffer.startIndex...nlRange.lowerBound)
            lines.append(lineData)
        }
        return lines
    }
}
