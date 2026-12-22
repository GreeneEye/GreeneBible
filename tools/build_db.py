#!/usr/bin/env python3
"""Build GreeneBible.sqlite from all source modules.

Inputs (data/sources/):
  kjvusfm/ webusfm/ asvusfm/  — eBible USFM text dirs
  YLT.zip BBE.zip DARBY.zip   — CrossWire SWORD zText packages (pysword)

Output: data/GreeneBible.sqlite with FTS5 full-text search.

Schema:
  meta(key,value)
  translations(code PK, name, description, sort_order)
  books(ord PK, usfm_id, name, abbrev, testament)
  verses(id PK AUTOINCREMENT, book_ord INT, chapter INT, verse INT,
         translation TEXT, text TEXT,
         UNIQUE(book_ord, chapter, verse, translation))
  word_links(verse_rowid INT, word TEXT, strong TEXT)      -- KJV/WEB only
  footnotes(verse_rowid INT, ref TEXT, text TEXT)          -- KJV only
  verses_fts (FTS5 over verses.text)

Usage: python3 tools/build_db.py [--out data/GreeneBible.sqlite]
"""
import argparse
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "sources"
sys.path.insert(0, str(ROOT / "tools"))

from bible_books import BOOKS, ALL_BOOKS, resolve_book  # noqa: E402
from usfm_parser import parse_usfm_file  # noqa: E402

# (code, dir_or_zip, name, description)
USFM_TRANSLATIONS = [
    ("KJV", "kjvusfm", "King James Version", "King James Version (1769 edition), public domain."),
    ("WEB", "webusfm", "World English Bible", "World English Bible, public domain."),
    ("ASV", "asvusfm", "American Standard Version", "American Standard Version (1901), public domain."),
]

SWORD_TRANSLATIONS = [
    ("YLT",   "YLT.zip",   "Young's Literal Translation", "Young's Literal Translation (1862), public domain."),
    ("BBE",   "BBE.zip",   "Basic English Bible", "The Bible in Basic English, public domain."),
    ("DARBY", "DARBY.zip", "Darby Bible", "Darby Bible (1865/1890), public domain - copy freely."),
]

# Additional-language USFM modules (code, dir, name, description).
LANGUAGE_TRANSLATIONS = [
    ("RV1909", "spav1909usfm",   "Reina Valera 1909", "Spanish — Santa Biblia Reina Valera 1909, public domain."),
    ("LUT",    "deluthusfm",     "Lutherbibel 1912",  "German — Luther Bible 1912, public domain."),
    ("LSG",    "fralsgusfm",     "Louis Segond 1910", "French — Louis Segond 1910, public domain."),
    ("DIOD",   "itadiodatiusfm", "Bibbia Diodati",    "Italian — Bibbia Diodati 1885, public domain."),
]


def create_schema(conn):
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS translations(
            code TEXT PRIMARY KEY, name TEXT NOT NULL,
            description TEXT, sort_order INTEGER DEFAULT 0);
        CREATE TABLE IF NOT EXISTS books(
            ord INTEGER PRIMARY KEY, usfm_id TEXT NOT NULL,
            name TEXT NOT NULL, abbrev TEXT NOT NULL, testament TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS verses(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            book_ord INTEGER NOT NULL, chapter INTEGER NOT NULL, verse INTEGER NOT NULL,
            translation TEXT NOT NULL, text TEXT NOT NULL,
            UNIQUE(book_ord, chapter, verse, translation));
        CREATE INDEX IF NOT EXISTS ix_verses_ref ON verses(book_ord, chapter, verse);
        CREATE INDEX IF NOT EXISTS ix_verses_trans ON verses(translation, book_ord, chapter);
        CREATE TABLE IF NOT EXISTS word_links(
            verse_rowid INTEGER NOT NULL, word TEXT NOT NULL, strong TEXT NOT NULL);
        CREATE INDEX IF NOT EXISTS ix_wordlinks_strong ON word_links(strong);
        CREATE TABLE IF NOT EXISTS footnotes(
            verse_rowid INTEGER NOT NULL, ref TEXT, text TEXT NOT NULL);
    """)


def insert_books(conn):
    conn.executemany(
        "INSERT OR REPLACE INTO books(ord, usfm_id, name, abbrev, testament) VALUES (?,?,?,?,?)",
        [(b["ord"], b["usfm_id"], b["name"], b["abbrev"], b["testament"]) for b in ALL_BOOKS],
    )


def insert_usfm_translation(conn, code, dirname, name, desc):
    path = SRC / dirname
    files = sorted(path.glob("[0-9][0-9]-*.usfm"))
    if not path.is_dir() or not files:
        raise SystemExit(f"USFM dir missing/empty: {path}")

    stats = {"verses": 0, "words": 0, "footnotes": 0, "files": 0}
    for fp in files:
        book_id, records = parse_usfm_file(fp)
        ord_ = resolve_book(book_id) if book_id else None
        if ord_ is None:
            continue  # apocrypha / front matter — skip non-canonical books
        stats["files"] += 1
        wrows, fnrows = [], []
        for r in records:
            cur = conn.execute(
                "INSERT OR REPLACE INTO verses(book_ord, chapter, verse, translation, text) VALUES (?,?,?,?,?)",
                (ord_, r.chapter, r.verse, code, r.text),
            )
            vid = cur.lastrowid
            if vid is None:  # duplicate on re-run; fetch existing id
                vid = conn.execute(
                    "SELECT id FROM verses WHERE book_ord=? AND chapter=? AND verse=? AND translation=?",
                    (ord_, r.chapter, r.verse, code)).fetchone()[0]
            stats["verses"] += 1
            for word, strong in r.words:
                if strong:
                    wrows.append((vid, word, strong))
                    stats["words"] += 1
            for ref, ftext in r.footnotes:
                fnrows.append((vid, ref, ftext))
                stats["footnotes"] += 1
        conn.executemany("INSERT INTO word_links(verse_rowid, word, strong) VALUES (?,?,?)", wrows)
        conn.executemany("INSERT INTO footnotes(verse_rowid, ref, text) VALUES (?,?,?)", fnrows)

    conn.execute("INSERT OR REPLACE INTO translations(code,name,description) VALUES (?,?,?)",
                 (code, name, desc))
    return stats

def insert_sword_translation(conn, code, zipname, name, desc):
    try:
        from pysword.modules import SwordModules
    except ImportError:
        raise SystemExit("pysword required for SWORD modules: pip install pysword")

    zpath = SRC / zipname
    if not zpath.exists():
        raise SystemExit(f"SWORD package missing: {zpath}")

    modules = SwordModules(str(zpath))
    found = modules.parse_modules()
    keys = list(found.keys()) if hasattr(found, "keys") else []
    key = next((k for k in keys if k.lower() == code.lower()), keys[0] if keys else code)
    bible = modules.get_bible_from_module(key)
    st = bible.get_structure()

    tag_re = re.compile(r"<[^>]+>")

    def clean(txt):
        s = tag_re.sub("", "" if txt is None else str(txt))
        return re.sub(r"\s+", " ", s).strip()

    stats = {"verses": 0, "files": 0}
    for testament in ("ot", "nt"):
        for book in st._books[testament]:
            # SWORD modules may use abbreviated osis_name ('Deut','Josh','Ezek');
            # try osis first, then the full book name.
            ord_ = resolve_book(getattr(book, "osis_name", "") or "")
            if ord_ is None:
                ord_ = resolve_book(book.name)
            if ord_ is None:
                continue
            stats["files"] += 1
            for ch in range(1, book.num_chapters + 1):
                idxs = list(book.get_indicies(ch))
                # Fast path: one chapter-level fetch; split raw text on newlines
                # (verse boundary) BEFORE whitespace cleanup.
                raw = bible.get(books=[book.name], chapters=[ch]) or ""
                parts = [clean(p) for p in str(raw).split("\n")]
                if len(parts) != len(idxs):
                    # Mismatch: fall back to per-verse fetch (safe but slower).
                    parts = []
                    for v in idxs:
                        t = clean(bible.get(books=[book.name], chapters=[ch], verses=[v]))
                        parts.append(t if t else "")
                for i, txt in enumerate(parts[: len(idxs)], start=1):
                    if not txt:
                        continue
                    conn.execute(
                        "INSERT OR REPLACE INTO verses(book_ord, chapter, verse, translation, text) VALUES (?,?,?,?,?)",
                        (ord_, ch, i, code, txt),
                    )
                    stats["verses"] += 1

    conn.execute("INSERT OR REPLACE INTO translations(code,name,description) VALUES (?,?,?)",
                 (code, name, desc))
    return stats


def build_fts(conn):
    conn.executescript("""
        CREATE VIRTUAL TABLE IF NOT EXISTS verses_fts USING fts5(text, content=verses, content_rowid=id);
    """)
    conn.execute("INSERT INTO verses_fts(rowid, text) SELECT id, text FROM verses")


def build_one_translation(out_path, spec):
    """Build a single-translation SQLite DB. Returns stats dict."""
    code, source, name, desc = spec["code"], spec["source"], spec["name"], spec["desc"]
    out = Path(out_path)
    if out.exists():
        out.unlink()
    conn = sqlite3.connect(str(out))
    conn.execute("PRAGMA journal_mode=OFF")
    conn.execute("PRAGMA synchronous=OFF")

    create_schema(conn)
    insert_books(conn)

    st = {"verses": 0, "words": 0, "footnotes": 0, "files": 0}
    if source["kind"] == "usfm-dir":
        st = insert_usfm_translation(conn, code, source["value"], name, desc)
    else:
        st = insert_sword_translation(conn, code, source["value"], name, desc)

    build_fts(conn)
    conn.execute("INSERT OR REPLACE INTO meta(key,value) VALUES ('built_at', datetime('now'))")
    conn.execute("INSERT OR REPLACE INTO meta(key,value) VALUES ('translation_code', ?)", (code,))
    conn.commit()
    n = conn.execute("SELECT COUNT(*) FROM verses").fetchone()[0]
    nb = conn.execute("SELECT COUNT(DISTINCT book_ord) FROM verses").fetchone()[0]
    conn.close()
    return {**st, "db_rows": n, "db_books": nb, "size_bytes": out.stat().st_size}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", default=str(ROOT / "data" / "build"))
    ap.add_argument("--combined", action="store_true",
                    help="also produce one combined DB (dev only; >100MB, not for GitHub)")
    args = ap.parse_args()

    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)

    specs = []
    for code, dirname, name, desc in USFM_TRANSLATIONS:
        specs.append({"code": code, "source": {"kind": "usfm-dir", "value": dirname},
                      "name": name, "desc": desc})
    for code, zipname, name, desc in SWORD_TRANSLATIONS:
        specs.append({"code": code, "source": {"kind": "sword-zip", "value": zipname},
                      "name": name, "desc": desc})
    for code, dirname, name, desc in LANGUAGE_TRANSLATIONS:
        specs.append({"code": code, "source": {"kind": "usfm-dir", "value": dirname},
                      "name": name, "desc": desc})

    results = []
    import hashlib, json
    for spec in specs:
        db_path = outdir / f"GreeneBible-{spec['code']}.sqlite"
        st = build_one_translation(db_path, spec)
        print(f"  {spec['code']:5s} {st['verses']:6d} verses | {st['db_books']} books | "
              f"{st['size_bytes']/1048576:5.1f} MB -> {db_path.name}")
        h = hashlib.sha256()
        with open(db_path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        results.append({
            "code": spec["code"], "name": spec["name"], "description": spec["desc"],
            "file": db_path.name, "verses": st["verses"], "books": st["db_books"],
            "size_bytes": st["size_bytes"], "sha256": h.hexdigest(),
        })

    (outdir / "manifest.json").write_text(
        json.dumps({"translations": results}, indent=2) + "\n", encoding="utf-8")

    if args.combined:
        combined = outdir.parent / "GreeneBible-combined.sqlite"
        conn = sqlite3.connect(str(combined))
        conn.execute("PRAGMA journal_mode=OFF")
        create_schema(conn)
        insert_books(conn)
        for spec in specs:
            src = sqlite3.connect(str(outdir / f"GreeneBible-{spec['code']}.sqlite"))
            for row in src.execute("SELECT book_ord, chapter, verse, text FROM verses"):
                conn.execute("INSERT OR REPLACE INTO verses(book_ord,chapter,verse,translation,text) VALUES (?,?,?,?,?)",
                             (*row, spec["code"]))
            src.close()
        build_fts(conn)
        conn.commit()
        conn.close()
        print(f"  combined: {combined} ({combined.stat().st_size/1048576:.1f} MB) [dev only]")

    total = sum(r["verses"] for r in results)
    print(f"\nDone: {len(results)} translation DBs, {total:,} verse rows total")


if __name__ == "__main__":
    main()