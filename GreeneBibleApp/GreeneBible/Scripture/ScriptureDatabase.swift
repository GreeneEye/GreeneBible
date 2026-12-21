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
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)