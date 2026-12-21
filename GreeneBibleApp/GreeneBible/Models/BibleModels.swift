import Foundation

/// Canonical book metadata matching GreeneBible DB ordering 1–66.
struct BookInfo: Identifiable, Hashable {
    var id: Int { ordinal }
    let ordinal: Int          // 1..66, matches verses.book_ord
    let name: String
    let abbrev: String
    let testament: String     // "OT" | "NT"
    let chapterCount: Int

    static func all() -> [BookInfo] {
        // Standard 66-book table; chapter counts come from the DB at load time.
        BibleBooks.table.map { BookInfo(ordinal: $0.0, name: $0.1, abbrev: $0.2, testament: $0.3, chapterCount: 0) }
    }
}

/// Static canonical book table (ordinal, name, abbrev, testament).
enum BibleBooks {
    static let table: [(Int, String, String, String)] = [
        (1,"Genesis","Gen","OT"),(2,"Exodus","Exo","OT"),(3,"Leviticus","Lev","OT"),
        (4,"Numbers","Num","OT"),(5,"Deuteronomy","Deut","OT"),(6,"Joshua","Josh","OT"),
        (7,"Judges","Judg","OT"),(8,"Ruth","Ruth","OT"),(9,"1 Samuel","1Sam","OT"),
        (10,"2 Samuel","2Sam","OT"),(11,"1 Kings","1Kgs","OT"),(12,"2 Kings","2Kgs","OT"),
        (13,"1 Chronicles","1Chr","OT"),(14,"2 Chronicles","2Chr","OT"),(15,"Ezra","Ezra","OT"),
        (16,"Nehemiah","Neh","OT"),(17,"Esther","Esth","OT"),(18,"Job","Job","OT"),
        (19,"Psalms","Psa","OT"),(20,"Proverbs","Prov","OT"),(21,"Ecclesiastes","Eccl","OT"),
        (22,"Song of Songs","Song","OT"),(23,"Isaiah","Isa","OT"),(24,"Jeremiah","Jer","OT"),
        (25,"Lamentations","Lam","OT"),(26,"Ezekiel","Ezek","OT"),(27,"Daniel","Dan","OT"),
        (28,"Hosea","Hos","OT"),(29,"Joel","Joel","OT"),(30,"Amos","Amos","OT"),
        (31,"Obadiah","Obad","OT"),(32,"Jonah","Jon","OT"),(33,"Micah","Mic","OT"),
        (34,"Nahum","Nah","OT"),(35,"Habakkuk","Hab","OT"),(36,"Zephaniah","Zeph","OT"),
        (37,"Haggai","Hag","OT"),(38,"Zechariah","Zech","OT"),(39,"Malachi","Mal","OT"),
        (40,"Matthew","Matt","NT"),(41,"Mark","Mark","NT"),(42,"Luke","Luke","NT"),
        (43,"John","John","NT"),(44,"Acts","Acts","NT"),(45,"Romans","Rom","NT"),
        (46,"1 Corinthians","1Cor","NT"),(47,"2 Corinthians","2Cor","NT"),(48,"Galatians","Gal","NT"),
        (49,"Ephesians","Eph","NT"),(50,"Philippians","Phil","NT"),(51,"Colossians","Col","NT"),
        (52,"1 Thessalonians","1Thess","NT"),(53,"2 Thessalonians","2Thess","NT"),
        (54,"1 Timothy","1Tim","NT"),(55,"2 Timothy","2Tim","NT"),(56,"Titus","Titus","NT"),
        (57,"Philemon","Phlm","NT"),(58,"Hebrews","Heb","NT"),(59,"James","Jas","NT"),
        (60,"1 Peter","1Pet","NT"),(61,"2 Peter","2Pet","NT"),(62,"1 John","1John","NT"),
        (63,"2 John","2John","NT"),(64,"3 John","3John","NT"),(65,"Jude","Jude","NT"),
        (66,"Revelation","Rev","NT"),
    ]
}

/// A single verse as returned from the database.
struct Verse: Identifiable, Hashable {
    var id: String { "\(translation):\(bookOrdinal):\(chapter):\(verse)" }
    let translation: String
    let bookOrdinal: Int
    let chapter: Int
    let verse: Int
    let text: String

    /// Reference string like "Jhn 3:16" using abbreviations would need lookup;
    /// keep simple for now.
    static func refName(bookOrdinal: Int) -> String {
        BibleBooks.table.first(where: { $0.0 == bookOrdinal })?.1 ?? "?"
    }
}

/// Chapter-level info used by the reader's chapter picker strip.
struct ChapterSummary: Identifiable, Hashable {
    var id: Int { number }
    let translation: String
    let bookOrdinal: Int
    let number: Int
    let verseCount: Int
}