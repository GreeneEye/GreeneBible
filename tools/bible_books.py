"""Canonical book table for GreeneBible: 66 Protestant books in standard order.

Each entry: (ordinal, usfm_id, name, abbrev, testament, match_keys)
Alias resolution handles variant IDs across source modules
(e.g. eBible uses EZK/JOL/NAM/LUK/JHN/PHM; SWORD/zText modules use names).
"""

BOOKS = [
    (1,  "GEN", "Genesis",         "Gen",  "OT", {"gen","genesis"}),
    (2,  "EXO", "Exodus",          "Exo",  "OT", {"exo","exodus","exod"}),
    (3,  "LEV", "Leviticus",       "Lev",  "OT", {"lev","leviticus"}),
    (4,  "NUM", "Numbers",         "Num",  "OT", {"num","numbers"}),
    (5,  "DEU", "Deuteronomy",     "Deut", "OT", {"deu","deuteronomy","dt"}),
    (6,  "JOS", "Joshua",          "Josh", "OT", {"jos","joshua"}),
    (7,  "JDG", "Judges",          "Judg", "OT", {"jdg","judges","judg"}),
    (8,  "RUT", "Ruth",            "Ruth", "OT", {"rut","ruth"}),
    (9,  "1SA", "1 Samuel",        "1Sam", "OT", {"1sa","1sam","1samuel","isamuel","first samuel"}),
    (10, "2SA", "2 Samuel",        "2Sam", "OT", {"2sa","2sam","2samuel","iisamuel","second samuel"}),
    (11, "1KI", "1 Kings",         "1Kgs", "OT", {"1ki","1kgs","1kings","ikings","first kings"}),
    (12, "2KI", "2 Kings",         "2Kgs", "OT", {"2ki","2kgs","2kings","iikings","second kings"}),
    (13, "1CH", "1 Chronicles",    "1Chr", "OT", {"1ch","1chr","1chronicles","ichronicles","first chronicles"}),
    (14, "2CH", "2 Chronicles",    "2Chr", "OT", {"2ch","2chr","2chronicles","iichronicles","second chronicles"}),
    (15, "EZR", "Ezra",            "Ezra", "OT", {"ezr","ezra"}),
    (16, "NEH", "Nehemiah",        "Neh",  "OT", {"neh","nehemiah"}),
    (17, "EST", "Esther",          "Esth", "OT", {"est","esther"}),
    (18, "JOB", "Job",             "Job",  "OT", {"job"}),
    (19, "PSA", "Psalms",          "Psa",  "OT", {"psa","psalm","psalms","ps","salmi"}),
    (20, "PRO", "Proverbs",        "Prov", "OT", {"pro","proverbs","prv"}),
    (21, "ECC", "Ecclesiastes",    "Eccl", "OT", {"ecc","ecclesiastes","eccl","qoheleth"}),
    (22, "SNG", "Song of Songs",   "Song", "OT", {"sng","song","songs","sos","song of songs","song of solomon","canticles"}),
    (23, "ISA", "Isaiah",          "Isa",  "OT", {"isa","isaiah"}),
    (24, "JER", "Jeremiah",        "Jer",  "OT", {"jer","jeremiah"}),
    (25, "LAM", "Lamentations",    "Lam",  "OT", {"lam","lamentations"}),
    (26, "EZK", "Ezekiel",         "Ezek", "OT", {"ezk","eze","ezekiel"}),
    (27, "DAN", "Daniel",          "Dan",  "OT", {"dan","daniel"}),
    (28, "HOS", "Hosea",           "Hos",  "OT", {"hos","hosea"}),
    (29, "JOE", "Joel",            "Joel", "OT", {"joe","joel","jol"}),
    (30, "AMO", "Amos",            "Amos", "OT", {"amo","amos"}),
    (31, "OBA", "Obadiah",         "Obad", "OT", {"oba","obadiah","obs"}),
    (32, "JON", "Jonah",           "Jon",  "OT", {"jon","jonah"}),
    (33, "MIC", "Micah",           "Mic",  "OT", {"mic","micah"}),
    (34, "NAH", "Nahum",           "Nah",  "OT", {"nah","nahum","nam","nahm"}),
    (35, "HAB", "Habakkuk",        "Hab",  "OT", {"hab","habakkuk"}),
    (36, "ZEP", "Zephaniah",       "Zeph", "OT", {"zep","zephaniah"}),
    (37, "HAG", "Haggai",          "Hag",  "OT", {"hag","haggai"}),
    (38, "ZEC", "Zechariah",       "Zech", "OT", {"zec","zechariah","zech"}),
    (39, "MAL", "Malachi",         "Mal",  "OT", {"mal","malachi"}),
    (40, "MAT", "Matthew",         "Matt", "NT", {"mat","matt","mathew"}),
    (41, "MRK", "Mark",            "Mark", "NT", {"mrk","mark"}),
    (42, "LUK", "Luke",            "Luke", "NT", {"luk","luke"}),
    (43, "JHN", "John",            "John", "NT", {"jhn","john"}),
    (44, "ACT", "Acts",            "Acts", "NT", {"act","acts"}),
    (45, "ROM", "Romans",          "Rom",  "NT", {"rom","romans","rms"}),
    (46, "1CO", "1 Corinthians",   "1Cor", "NT", {"1co","1cor","icor","first corinthians"}),
    (47, "2CO", "2 Corinthians",   "2Cor", "NT", {"2co","2cor","second corinthians"}),
    (48, "GAL", "Galatians",       "Gal",  "NT", {"gal","galatians"}),
    (49, "EPH", "Ephesians",       "Eph",  "NT", {"eph","ephesians"}),
    (50, "PHP", "Philippians",     "Phil", "NT", {"php","phil","philippians","phlp"}),
    (51, "COL", "Colossians",      "Col",  "NT", {"col","cols","colossians"}),
    (52, "1TH", "1 Thessalonians", "1Thess","NT",{"1th","1thess","first thessalonians"}),
    (53, "2TH", "2 Thessalonians", "2Thess","NT",{"2th","2thess","second thessalonians"}),
    (54, "1TI", "1 Timothy",       "1Tim", "NT", {"1ti","1tim","first timothy"}),
    (55, "2TI", "2 Timothy",       "2Tim", "NT", {"2ti","2tim","second timothy"}),
    (56, "TIT", "Titus",           "Titus","NT", {"tit","titus"}),
    (57, "PHM", "Philemon",        "Phlm", "NT", {"phm","phlm","philemon"}),
    (58, "HEB", "Hebrews",         "Heb",  "NT", {"heb","hebrews"}),
    (59, "JAS", "James",           "Jas",  "NT", {"jas","james"}),
    (60, "1PE", "1 Peter",         "1Pet", "NT", {"1pe","1pet","first peter"}),
    (61, "2PE", "2 Peter",         "2Pet", "NT", {"2pe","2pet","second peter"}),
    (62, "1JN", "1 John",          "1John","NT", {"1jn","1john","first john"}),
    (63, "2JN", "2 John",          "2John","NT", {"2jn","2john","second john"}),
    (64, "3JN", "3 John",          "3John","NT", {"3jn","3john","third john"}),
    (65, "JUD", "Jude",            "Jude", "NT", {"jud","jude"}),
    (66, "REV", "Revelation",      "Rev",  "NT", {"rev","revelation","apocalypse"}),
]


def normalize_key(s):
    """Lowercase; collapse whitespace and punctuation to single spaces."""
    out = []
    for ch in str(s).lower():
        if ch.isalnum():
            out.append(ch)
        elif out and out[-1] != ' ':
            out.append(' ')
    return ''.join(out).strip()


# Flat lookup: normalized match key -> ordinal. First wins for duplicates.
_LOOKUP = {}
for _b in BOOKS:
    for _k in _b[5]:
        _LOOKUP.setdefault(_k, _b[0])


def resolve_book(raw):
    """Resolve a book identifier (USFM id, full name, abbreviation) to its
    canonical ordinal 1-66. Returns None for non-canonical books (apocrypha).
    Exact-match only — no prefix guessing, which previously mis-mapped
    'Judg' -> Jude and dropped Psalms ('Ps')."""
    key = normalize_key(raw)
    if not key:
        return None
    return _LOOKUP.get(key)


def book_by_ordinal(ord_):
    for b in BOOKS:
        if b[0] == ord_:
            return {"ord": b[0], "usfm_id": b[1], "name": b[2], "abbrev": b[3], "testament": b[4]}
    raise KeyError(ord_)


ALL_BOOKS = [{"ord": b[0], "usfm_id": b[1], "name": b[2], "abbrev": b[3], "testament": b[4]} for b in BOOKS]