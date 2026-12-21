import Foundation

/// One curated/daily verse selection for Home & notifications.
struct DailyVerse {
    let bookOrdinal: Int
    let chapter: Int
    let verse: Int
    let text: String

    var refText: String {
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "?"
        return "\(name) \(chapter):\(verse)"
    }
}

/// Verse-of-the-day service: deterministic daily pick seeded by the calendar date,
/// drawn from the KJV database (always bundled). No curation list needed — every
/// verse is a candidate and the same day always yields the same verse.
final class VerseOfDayService {
    static let shared = VerseOfDayService()

    private init() {}

    /// Total verses in the KJV translation, cached after first query.
    private var kjvVerseCount: Int?

    /// Pick today's verse from `db`. Falls back to a stable placeholder if the DB is empty.
    func verseOfTheDay(from db: ScriptureDatabase?) -> DailyVerse? {
        guard let db else { return nil }
        let total = cachedTotal(db)
        guard total > 0 else { return nil }

        // Stable seed: yyyymmdd → uniform index in [0, total).
        let dayKey = Int(Date().timeIntervalSince1970 / 86400)   // days since epoch
        var hasher = Hasher()
        hasher.combine(dayKey)
        hasher.combine("GreeneBibleVotD")
        let index = abs(hasher.finalize()) % total

        // ORDER BY id makes the rowid ordering deterministic for OFFSET lookups.
        let rows = db.singleVerse(byRowIndex: index)
        if let v = rows {
            return DailyVerse(bookOrdinal: v.bookOrdinal, chapter: v.chapter,
                              verse: v.verse, text: v.text)
        }
        // Fallback: first verse of Genesis 1 (always present in every translation).
        guard let any = db.verses(bookOrdinal: 1, chapter: 1).first else { return nil }
        return DailyVerse(bookOrdinal: any.bookOrdinal, chapter: any.chapter,
                          verse: any.verse, text: any.text)
    }

    private func cachedTotal(_ db: ScriptureDatabase) -> Int {
        if let c = kjvVerseCount { return c }
        let c = db.verseTotal()
        kjvVerseCount = c
        return c
    }
}