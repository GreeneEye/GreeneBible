import Foundation
import SQLite3

/// Read-only wrapper around a GreeneBible translation .sqlite file.
/// Opened with SQLITE_OPEN_FULLMUTEX so cached handles are safe to use from
/// background tasks while the app continues serving other queries.
final class ScriptureDatabase {
    private var db: OpaquePointer?
    let translationCode: String
    let url: URL

    init?(url: URL, translationCode: String) {
        self.url = url
        self.translationCode = translationCode
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(url.path, &db, flags, nil) != SQLITE_OK {
            db = nil
            return nil
        }
    }

    deinit { sqlite3_close(db) }

    private func columnText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: c)
    }

    // MARK: - Public API (synchronous; call from a background task)

    /// All 66 canonical books with their chapter counts for this translation.
    func books() -> [BookInfo] {
        let sql = """
            SELECT b.ord, b.name, b.abbrev, b.testament,
                   (SELECT COUNT(DISTINCT v.chapter) FROM verses v
                     WHERE v.book_ord = b.ord AND v.translation = ?) AS chapters
            FROM books b ORDER BY b.ord
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_text(stmt, 1, translationCode, -1, SQLITE_TRANSIENT) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        var result: [BookInfo] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            result.append(BookInfo(
                ordinal: Int(sqlite3_column_int(stmt, 0)),
                name: columnText(stmt, 1) ?? "",
                abbrev: columnText(stmt, 2) ?? "",
                testament: columnText(stmt, 3) ?? "OT",
                chapterCount: Int(sqlite3_column_int(stmt, 4))))
        }
        return result
    }

    /// Distinct chapter numbers for a book.
    func chapters(bookOrdinal: Int) -> [Int] {
        let sql = "SELECT DISTINCT chapter FROM verses WHERE book_ord=? AND translation=? ORDER BY chapter"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_text(stmt, 2, translationCode, -1, SQLITE_TRANSIENT)
        var out: [Int] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Int(sqlite3_column_int(stmt, 0)))
        }
        return out
    }

    /// Verses for one chapter, ordered. Returns [] if the DB lacks that location.
    func verses(bookOrdinal: Int, chapter: Int, translationOverride: String? = nil) -> [Verse] {
        let code = translationOverride ?? translationCode
        let sql = """
            SELECT book_ord, chapter, verse, text
            FROM verses WHERE book_ord=? AND chapter=? AND translation=?
            ORDER BY verse
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_int(stmt, 2, Int32(chapter))
        sqlite3_bind_text(stmt, 3, code, -1, SQLITE_TRANSIENT)
        var out: [Verse] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Verse(
                translation: code,
                bookOrdinal: Int(sqlite3_column_int(stmt, 0)),
                chapter: Int(sqlite3_column_int(stmt, 1)),
                verse: Int(sqlite3_column_int(stmt, 2)),
                text: columnText(stmt, 3) ?? ""))
        }
        return out.filter { !$0.text.isEmpty }
    }

    /// Verse count for a chapter (cheap; used by the reading-plans phase later).
    func verseCount(bookOrdinal: Int, chapter: Int) -> Int {
        let sql = "SELECT COUNT(*) FROM verses WHERE book_ord=? AND chapter=? AND translation=?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_int(stmt, 2, Int32(chapter))
        sqlite3_bind_text(stmt, 3, translationCode, -1, SQLITE_TRANSIENT)
        return sqlite3_step(stmt) == SQLITE_ROW ? Int(sqlite3_column_int(stmt, 0)) : 0
    }

    /// Single verse by exact reference (used by hope quotes & deep links).
    func verse(bookOrdinal: Int, chapter: Int, verseNumber: Int) -> Verse? {
        let sql = "SELECT book_ord, chapter, verse, text FROM verses WHERE book_ord=? AND chapter=? AND verse=? AND translation=?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_int(stmt, 2, Int32(chapter))
        sqlite3_bind_int(stmt, 3, Int32(verseNumber))
        sqlite3_bind_text(stmt, 4, translationCode, -1, SQLITE_TRANSIENT)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let text = columnText(stmt, 3) ?? ""
        guard !text.isEmpty else { return nil }
        return Verse(translation: translationCode,
                     bookOrdinal: Int(sqlite3_column_int(stmt, 0)),
                     chapter: Int(sqlite3_column_int(stmt, 1)),
                     verse: Int(sqlite3_column_int(stmt, 2)),
                     text: text)
    }

    /// First verse of every chapter in a book — powers the outline's per-chapter
    /// "general message" preview. Returns [(chapterNumber, openingVerseText)] sorted by chapter.
    func chapterOpenings(bookOrdinal: Int) -> [(chapter: Int, opening: String)] {
        let sql = """
            SELECT v.chapter, MIN(v.verse), v.text
            FROM verses v
            JOIN (SELECT chapter, MIN(verse) AS mv FROM verses
                  WHERE book_ord=? AND translation=? GROUP BY chapter) m
              ON v.chapter = m.chapter AND v.verse = m.mv
            WHERE v.book_ord=? AND v.translation=?
            ORDER BY v.chapter
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_text(stmt, 2, translationCode, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(stmt, 3, Int32(bookOrdinal))
        sqlite3_bind_text(stmt, 4, translationCode, -1, SQLITE_TRANSIENT)
        var out: [(Int, String)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let ch = Int(sqlite3_column_int(stmt, 0))
            let text = columnText(stmt, 2) ?? ""
            if !text.isEmpty { out.append((ch, text)) }
        }
        return out
    }

    /// FTS5 full-text search over this translation's verses, ordered by relevance.
    /// `match` must already be a sanitized FTS query string (see SearchService.sanitize).
    func searchFTS(match: String, translationCode: String, limit: Int = 25) -> [SearchHit] {
        // verses_fts is an external-content/rowid table whose rowid maps to verses.id.
        let sql = """
            SELECT v.book_ord, v.chapter, v.verse, v.text
            FROM verses_fts f
            JOIN verses v ON v.id = f.rowid
            WHERE f.verses_fts MATCH ? AND v.translation = ?
            ORDER BY rank
            LIMIT ?
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        if sqlite3_bind_text(stmt, 1, match, -1, SQLITE_TRANSIENT) != SQLITE_OK { return [] }
        sqlite3_bind_text(stmt, 2, translationCode, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(stmt, 3, Int32(limit))
        var out: [SearchHit] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let text = columnText(stmt, 3) ?? ""
            guard !text.isEmpty else { continue }
            out.append(SearchHit(
                code: translationCode,
                bookOrdinal: Int(sqlite3_column_int(stmt, 0)),
                chapter: Int(sqlite3_column_int(stmt, 1)),
                verse: Int(sqlite3_column_int(stmt, 2)),
                text: text))
        }
        return out
    }

    /// Word links for one verse: (word, strong) pairs in reading order.
    /// KJV/WEB DBs populate this from USFM \w markup; others return [].
    func wordLinks(bookOrdinal: Int, chapter: Int, verse: Int) -> [(word: String, strong: String)] {
        let sql = """
            SELECT wl.word, wl.strong
            FROM word_links wl
            JOIN verses v ON v.id = wl.verse_rowid
            WHERE v.book_ord=? AND v.chapter=? AND v.verse=? AND v.translation=?
            ORDER BY wl.rowid
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_int(stmt, 2, Int32(chapter))
        sqlite3_bind_int(stmt, 3, Int32(verse))
        sqlite3_bind_text(stmt, 4, translationCode, -1, SQLITE_TRANSIENT)
        var out: [(String, String)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append((columnText(stmt, 0) ?? "", columnText(stmt, 1) ?? ""))
        }
        return out.map { (word: $0.0, strong: $0.1) }
    }

    /// Total verse rows for this translation (cached by callers for VotD lookups).
    func verseTotal() -> Int {
        let sql = "SELECT COUNT(*) FROM verses WHERE translation=?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, translationCode, -1, SQLITE_TRANSIENT)
        return sqlite3_step(stmt) == SQLITE_ROW ? Int(sqlite3_column_int(stmt, 0)) : 0
    }

    /// Deterministic verse lookup by zero-based index over `ORDER BY id` rows.
    /// Used by VerseOfDayService for stable daily picks without loading all verses.
    func singleVerse(byRowIndex index: Int) -> Verse? {
        let sql = """
            SELECT book_ord, chapter, verse, text
            FROM verses WHERE translation=?
            ORDER BY id LIMIT 1 OFFSET ?
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, translationCode, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int(stmt, 2, Int32(max(0, index)))
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let text = columnText(stmt, 3) ?? ""
        guard !text.isEmpty else { return nil }
        return Verse(translation: translationCode,
                     bookOrdinal: Int(sqlite3_column_int(stmt, 0)),
                     chapter: Int(sqlite3_column_int(stmt, 1)),
                     verse: Int(sqlite3_column_int(stmt, 2)),
                     text: text)
    }

    /// Footnotes attached to one verse (KJV DB only; empty elsewhere).
    func footnotes(bookOrdinal: Int, chapter: Int, verse: Int) -> [String] {
        let sql = """
            SELECT fn.text
            FROM footnotes fn
            JOIN verses v ON v.id = fn.verse_rowid
            WHERE v.book_ord=? AND v.chapter=? AND v.verse=? AND v.translation=?
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(bookOrdinal))
        sqlite3_bind_int(stmt, 2, Int32(chapter))
        sqlite3_bind_int(stmt, 3, Int32(verse))
        sqlite3_bind_text(stmt, 4, translationCode, -1, SQLITE_TRANSIENT)
        var out: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let t = columnText(stmt, 0), !t.isEmpty { out.append(t) }
        }
        return out
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)