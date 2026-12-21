import Foundation
import SwiftData

/// Compact reference identifying one verse across translations:
/// "CODE-bookOrd-chapter-verse", e.g. "KJV-43-3-16".
struct VerseKey {
    let translationCode: String
    let bookOrdinal: Int
    let chapter: Int
    let verse: Int

    var id: String { "\(translationCode)-\(bookOrdinal)-\(chapter)-\(verse)" }
    var refText: String {
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "?"
        return "\(name) \(chapter):\(verse)"
    }

    static func parse(_ id: String) -> VerseKey? {
        let parts = id.split(separator: "-").map(String.init)
        guard parts.count == 4,
              let ord = Int(parts[1]), let ch = Int(parts[2]), let v = Int(parts[3]) else { return nil }
        return VerseKey(translationCode: parts[0], bookOrdinal: ord, chapter: ch, verse: v)
    }
}

/// A saved user highlight (color + optional comment).
@Model
final class Highlight {
    var verseKey: String          // "KJV-43-3-16"
    var colorIndex: Int           // index into HighlightPalette
    var note: String?
    var createdAt: Date

    init(verseKey: String, colorIndex: Int = 0, note: String? = nil) {
        self.verseKey = verseKey
        self.colorIndex = colorIndex
        self.note = note
        self.createdAt = .now
    }
}

enum HighlightPalette {
    static let colors: [String] = ["yellow", "green", "blue", "orange", "pink"]
    static func name(at index: Int) -> String { colors[index % colors.count] }
}

/// A bookmark on a verse or chapter. Chapter bookmarks use verse 0.
@Model
final class Bookmark {
    var verseKey: String          // verse part is "0" for chapter bookmarks
    var label: String?            // user note shown under the ref
    var createdAt: Date

    init(verseKey: String, label: String? = nil) {
        self.verseKey = verseKey
        self.label = label
        self.createdAt = .now
    }
}

/// A free-form study note attached to a verse reference.
@Model
final class StudyNote {
    var verseKey: String
    var body: String
    var updatedAt: Date

    init(verseKey: String, body: String) {
        self.verseKey = verseKey
        self.body = body
        self.updatedAt = .now
    }
}