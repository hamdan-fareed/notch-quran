import Foundation

struct Chapter: Codable, Identifiable, Hashable {
    let id: Int
    let nameSimple: String
    let nameArabic: String
    let revelationPlace: String
    let versesCount: Int
    let translatedName: String

    enum CodingKeys: String, CodingKey {
        case id
        case nameSimple = "name_simple"
        case nameArabic = "name_arabic"
        case revelationPlace = "revelation_place"
        case versesCount = "verses_count"
        case translatedName = "translated_name"
    }
}

struct Verse: Codable, Identifiable, Hashable {
    let ayah: Int
    let verseKey: String
    let text: String

    var id: Int { ayah }

    enum CodingKeys: String, CodingKey {
        case ayah
        case verseKey = "verse_key"
        case text
    }
}

struct AyahTimestamp: Codable, Hashable {
    let ayah: Int
    let startMs: Int
    let endMs: Int

    enum CodingKeys: String, CodingKey {
        case ayah
        case startMs = "start_ms"
        case endMs = "end_ms"
    }
}

struct Reciter: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let isBuiltIn: Bool
    let folderPath: String?
}

enum NotchOpenTrigger: Equatable {
    case none
    case hover
    case shortcut
}

struct HotkeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var displayLabel: String

    static let defaultBinding = HotkeyBinding(
        keyCode: 1,           // kVK_ANSI_S
        carbonModifiers: 256, // cmdKey
        displayLabel: "⌘S"
    )
}
