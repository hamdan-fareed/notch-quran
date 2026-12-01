import Foundation

@MainActor
final class QuranDataStore: ObservableObject {
    @Published private(set) var chapters: [Chapter] = []
    @Published private(set) var reciters: [Reciter] = []

    private var versesBySurah: [Int: [Verse]] = [:]
    private var builtInTimestamps: [String: [Int: [AyahTimestamp]]] = [:]
    private var customTimestampsCache: [String: [Int: [AyahTimestamp]]] = [:]

    static let builtInReciterId = "abu_bakr_shatri"

    static let builtInReciterDefinitions: [(id: String, name: String)] = [
        ("abu_bakr_shatri", "Abu Bakr al-Shatri"),
        ("maher_al_muaiqly", "Maher al-Muaiqly"),
        ("yasser_al_dosari", "Yasser al-Dosari")
    ]

    static let builtInReciterIDs: Set<String> = Set(builtInReciterDefinitions.map(\.id))

    var customRecitersRootURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Notch Quran", isDirectory: true)
            .appendingPathComponent("CustomReciters", isDirectory: true)
    }

    init() {
        loadBundledChapters()
        loadBundledTranslation()
        loadBundledTimestamps()
        reloadReciters()
    }

    func verses(for surahId: Int) -> [Verse] {
        versesBySurah[surahId] ?? []
    }

    func chapter(for surahId: Int) -> Chapter? {
        chapters.first(where: { $0.id == surahId })
    }

    func timestamps(reciterId: String, surahId: Int) -> [AyahTimestamp] {
        if Self.builtInReciterIDs.contains(reciterId) {
            return builtInTimestamps[reciterId]?[surahId] ?? []
        }
        if let cached = customTimestampsCache[reciterId] {
            return cached[surahId] ?? []
        }
        let loaded = loadCustomTimestamps(for: reciterId)
        customTimestampsCache[reciterId] = loaded
        return loaded[surahId] ?? []
    }

    func audioURL(reciterId: String, surahId: Int) -> URL? {
        let padded = String(format: "%03d", surahId)
        if Self.builtInReciterIDs.contains(reciterId) {
            let candidates: [Bundle] = [Bundle.main, Bundle.module]
            for bundle in candidates {
                for ext in ["m4a", "mp3"] {
                    if let url = bundle.url(forResource: padded, withExtension: ext, subdirectory: "Audio/\(reciterId)")
                        ?? bundle.url(forResource: padded, withExtension: ext, subdirectory: "Resources/Audio/\(reciterId)") {
                        return url
                    }
                }
            }
            return nil
        }

        let reciterDir = customRecitersRootURL.appendingPathComponent(reciterId, isDirectory: true)
        for sub in ["audio", ""] {
            let dir = sub.isEmpty ? reciterDir : reciterDir.appendingPathComponent(sub, isDirectory: true)
            for stem in [padded, String(surahId)] {
                for ext in ["m4a", "mp3", "wav"] {
                    let candidate = dir.appendingPathComponent("\(stem).\(ext)")
                    if isNonEmptyFile(candidate) {
                        return candidate
                    }
                }
            }
        }
        return nil
    }

    func firstAvailableSurah(reciterId: String) -> Int? {
        if Self.builtInReciterIDs.contains(reciterId) { return 1 }
        for sid in 1...114 where audioURL(reciterId: reciterId, surahId: sid) != nil {
            return sid
        }
        return nil
    }

    private func isNonEmptyFile(_ url: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return false
        }
        return size.int64Value > 0
    }

    func reloadReciters() {
        var list: [Reciter] = Self.builtInReciterDefinitions.map { def in
            Reciter(
                id: def.id,
                name: def.name,
                isBuiltIn: true,
                folderPath: nil
            )
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: customRecitersRootURL.path),
           let contents = try? fm.contentsOfDirectory(
               at: customRecitersRootURL,
               includingPropertiesForKeys: [.isDirectoryKey],
               options: [.skipsHiddenFiles]
           ) {
            for folder in contents.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { continue }
                let id = folder.lastPathComponent
                let tsURL = folder.appendingPathComponent("timestamps.json")
                guard isNonEmptyFile(tsURL), firstAvailableSurah(reciterId: id) != nil else { continue }

                let metaURL = folder.appendingPathComponent("reciter.json")
                var displayName = id
                if let data = try? Data(contentsOf: metaURL),
                   let meta = try? JSONDecoder().decode(CustomReciterMetadata.self, from: data) {
                    displayName = meta.name
                }
                list.append(
                    Reciter(
                        id: id,
                        name: displayName,
                        isBuiltIn: false,
                        folderPath: folder.path
                    )
                )
            }
        }

        customTimestampsCache.removeAll()
        self.reciters = list
    }

    // MARK: - Private Bundle Loaders
    private func findBundleResource(name: String, ext: String, subdirectories: [String]) -> URL? {
        let bundles: [Bundle] = [Bundle.main, Bundle.module]
        for bundle in bundles {
            for sub in subdirectories {
                if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: sub) {
                    return url
                }
            }
            if let url = bundle.url(forResource: name, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    private func loadBundledChapters() {
        guard let url = findBundleResource(name: "chapters", ext: "json", subdirectories: ["Data", "Resources/Data"]),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Chapter].self, from: data) else {
            return
        }
        self.chapters = decoded
    }

    private func loadBundledTranslation() {
        guard let url = findBundleResource(name: "hilali_khan", ext: "json", subdirectories: ["Data", "Resources/Data"]),
              let data = try? Data(contentsOf: url),
              let rawDict = try? JSONDecoder().decode([String: [Verse]].self, from: data) else {
            return
        }
        var mapped: [Int: [Verse]] = [:]
        for (key, value) in rawDict {
            if let surahId = Int(key) {
                mapped[surahId] = value
            }
        }
        self.versesBySurah = mapped
    }

    private func loadBundledTimestamps() {
        for def in Self.builtInReciterDefinitions {
            guard let url = findBundleResource(
                name: "timestamps",
                ext: "json",
                subdirectories: ["Audio/\(def.id)", "Resources/Audio/\(def.id)"]
            ),
                  let data = try? Data(contentsOf: url),
                  let rawDict = try? JSONDecoder().decode([String: [AyahTimestamp]].self, from: data) else {
                continue
            }
            var mapped: [Int: [AyahTimestamp]] = [:]
            for (key, value) in rawDict {
                if let surahId = Int(key) {
                    mapped[surahId] = value
                }
            }
            builtInTimestamps[def.id] = mapped
        }
    }

    private func loadCustomTimestamps(for reciterId: String) -> [Int: [AyahTimestamp]] {
        let url = customRecitersRootURL
            .appendingPathComponent(reciterId, isDirectory: true)
            .appendingPathComponent("timestamps.json")
        guard let data = try? Data(contentsOf: url),
              let rawDict = try? JSONDecoder().decode([String: [AyahTimestamp]].self, from: data) else {
            return [:]
        }
        var mapped: [Int: [AyahTimestamp]] = [:]
        for (key, value) in rawDict {
            if let surahId = Int(key) {
                mapped[surahId] = value
            }
        }
        return mapped
    }
}

struct CustomReciterMetadata: Codable {
    let id: String
    let name: String
}
