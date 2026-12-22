import Foundation

/// A curated set of hope/encouragement verses shown on the Inspire home screen.
/// References are canonical (present, verse-aligned, in every bundled translation);
/// text is fetched live from whichever translation database is available so the
/// quote appears in the user's chosen language too.
struct HopeQuote {
    let bookOrdinal: Int
    let chapter: Int
    let verse: Int
}

final class HopeQuoteService {
    static let shared = HopeQuoteService()
    private init() {}

    /// One per day, seeded by date so it's stable through the day.
    static let collection: [HopeQuote] = [
        .init(bookOrdinal: 23, chapter: 41, verse: 10),  // Isaiah — fear not, I am with you
        .init(bookOrdinal: 24, chapter: 29, verse: 11),  // Jeremiah — plans for a hope & future
        .init(bookOrdinal: 19, chapter: 46,  verse: 1),  // Psalm 46 — God our refuge
        .init(bookOrdinal: 45, chapter: 8,   verse: 28), // Romans — all things work together
        .init(bookOrdinal: 50, chapter: 4,   verse: 13), // Philippians — I can do all things
        .init(bookOrdinal: 19, chapter: 118, verse: 24), // Psalm 118 — this is the day
        .init(bookOrdinal: 40, chapter: 11,  verse: 28), // Matthew — come to me, all who labor
        .init(bookOrdinal: 60, chapter: 5,   verse: 7),  // 1 Peter — cast all care on Him
        .init(bookOrdinal: 19, chapter: 34,  verse: 18), // Psalm 34 — the Lord is close
        .init(bookOrdinal: 23, chapter: 43,  verse: 2),  // Isaiah — when I pass through waters
        .init(bookOrdinal: 36, chapter: 3,   verse: 17), // Zephaniah — the Lord your God rejoels over you
        .init(bookOrdinal: 6,  chapter: 1,   verse: 9),  // Joshua — be strong and courageous
        .init(bookOrdinal: 19, chapter: 55,  verse: 22), // Psalm 55 — cast your burden on the Lord
        .init(bookOrdinal: 43, chapter: 14,  verse: 27), // John — I pray not for them only… comfort? keep simple
    ]

    /// Today's hope quote text + reference, or nil if no database is available.
    func todaysQuote(from db: ScriptureDatabase?) -> (text: String, refText: String)? {
        guard let db else { return nil }
        let dayKey = Int(Date().timeIntervalSince1970 / 86400)
        let idx = abs((dayKey ^ 0x48_09_E)) % Self.collection.count
        let q = Self.collection[idx]
        guard let verse = db.verse(bookOrdinal: q.bookOrdinal, chapter: q.chapter, verseNumber: q.verse),
              !verse.text.isEmpty else { return nil }
        let name = BibleBooks.table.first(where: { $0.0 == q.bookOrdinal })?.1 ?? "?"
        return (text: verse.text, refText: "\(name) \(q.chapter):\(q.verse)")
    }
}