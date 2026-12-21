import Foundation

/// One FTS hit: a verse located across any selected translation.
struct SearchHit: Identifiable, Hashable {
    var id: String { "\(code)-\(bookOrdinal)-\(chapter)-\(verse)" }
    let code: String          // translation code, e.g. "KJV"
    let bookOrdinal: Int
    let chapter: Int
    let verse: Int
    let text: String

    var refText: String {
        let name = BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "?"
        return "\(name) \(chapter):\(verse)"
    }
}

/// Full-text search over GreeneBible SQLite FTS5 indexes (verses_fts).
/// Runs each selected translation concurrently; results ordered by FTS rank.
@MainActor
enum SearchService {
    static func search(query: String, codes: [String], library: TranslationLibrary, limitPerCode: Int = 25) async -> [SearchHit] {
        let sanitized = sanitize(query)
        guard !sanitized.isEmpty else { return [] }

        // Resolve DB handles on the main actor first (ScriptureDatabase isn't Sendable).
        let dbs: [(String, ScriptureDatabase)] = codes.compactMap { code in
            guard let db = library.database(for: code) else { return nil }
            return (code, db)
        }

        var hits: [SearchHit] = []
        await withTaskGroup(of: [SearchHit].self) { group in
            for (code, db) in dbs {
                group.addTask { Self.query(db: db, code: code, match: sanitized, limit: limitPerCode) }
            }
            for await batch in group { hits.append(contentsOf: batch) }
        }
        // Interleave translations so the list reads KJV/WEB/ASV… per verse block.
        return mergeByVerse(hits)
    }

    /// Strip FTS5 syntax characters; keep letters, digits, spaces, hyphens, apostrophes.
    nonisolated private static func sanitize(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -'"))
        let cleaned = raw.unicodeScalars.filter { allowed.contains($0) }
        var tokens = String(String.UnicodeScalarView(cleaned))
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty && $0.count > 1 }
        // De-dupe case-insensitively.
        var seen = Set<String>()
        tokens = tokens.filter { seen.insert($0.lowercased()).inserted }
        guard !tokens.isEmpty else { return "" }
        // Phrase-quoted OR query: "mercy" OR "lovingkindness"
        return tokens.map { "\"\($0)\"" }.joined(separator: " OR ")
    }

    nonisolated private static func query(db: ScriptureDatabase, code: String, match: String, limit: Int) -> [SearchHit] {
        db.searchFTS(match: match, translationCode: code, limit: limit)
    }

    /// Group hits into verse blocks, then emit in canonical order: verses sorted by
    /// book/chapter/verse, and within a verse, translations in catalog order.
    nonisolated private static func mergeByVerse(_ hits: [SearchHit]) -> [SearchHit] {
        let translationOrder = ["KJV", "WEB", "ASV", "YLT", "BBE", "DARBY"]
        var groups: [String: [SearchHit]] = [:]
        for h in hits {
            groups["\(h.bookOrdinal)-\(h.chapter)-\(h.verse)", default: []].append(h)
        }
        var out: [SearchHit] = []
        let sortedKeys = groups.keys.sorted { lhs, rhs in
            // Both keys are "bookOrd-chapter-verse" with zero-padding-free ints; compare numerically via components.
            let l = lhs.split(separator: "-").compactMap { Int($0) }
            let r = rhs.split(separator: "-").compactMap { Int($0) }
            guard l.count == 3, r.count == 3 else { return lhs < rhs }
            for i in 0..<3 where l[i] != r[i] { return l[i] < r[i] }
            return false
        }
        for key in sortedKeys {
            let block = groups[key] ?? []
            out.append(contentsOf: block.sorted { a, b in
                (translationOrder.firstIndex(of: a.code) ?? 99) < (translationOrder.firstIndex(of: b.code) ?? 99)
            })
        }
        return out
    }
}