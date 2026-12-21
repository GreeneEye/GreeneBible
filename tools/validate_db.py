#!/usr/bin/env python3
"""Validate built translation DBs: book coverage, verse counts, cross-translation
alignment spot checks, FTS search, and auxiliary tables (Strong's, footnotes).

Usage: python3 tools/validate_db.py [--dir data/build]
"""
import argparse
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "data" / "build"

# Canonical verse-count expectations (standard Protestant canon).
# Small deltas are acceptable for literal translations with variant versification.
SPOT_CHECKS = [
    ("JHN", 3, 16),    # John 3:16 — the classic alignment test
    ("GEN", 1, 1),     # Genesis 1:1
    ("ROM", 8, 28),    # Romans 8:28
    ("PSA", 119, 105), # Psalm 119:105
]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default=str(BUILD))
    args = ap.parse_args()
    bdir = Path(args.dir)
    dbs = sorted(bdir.glob("GreeneBible-*.sqlite"))
    if not dbs:
        sys.exit(f"No DBs found in {bdir}")

    ok = True
    codes = []
    for db in dbs:
        conn = sqlite3.connect(str(db))
        code = db.stem.replace("GreeneBible-", "")
        codes.append(code)
        n_verses = conn.execute("SELECT COUNT(*) FROM verses").fetchone()[0]
        n_books = conn.execute("SELECT COUNT(DISTINCT book_ord) FROM verses").fetchone()[0]
        empties = conn.execute("SELECT COUNT(*) FROM verses WHERE TRIM(text)=''").fetchone()[0]
        # integrity of the unique key: duplicates would have errored on insert,
        # but confirm chapter/verse sane ranges
        bad = conn.execute(
            "SELECT COUNT(*) FROM verses WHERE chapter < 1 OR verse < 1").fetchone()[0]

        line = f"  {code:6s} verses={n_verses:6,d} books={n_books:2d} empty={empties} bad_ref={bad}"
        extras = []
        try:
            wl = conn.execute("SELECT COUNT(*) FROM word_links").fetchone()[0]
            if wl: extras.append(f"strongs={wl:,}")
        except sqlite3.OperationalError:
            pass
        try:
            fn = conn.execute("SELECT COUNT(*) FROM footnotes").fetchone()[0]
            if fn: extras.append(f"fn={fn:,}")
        except sqlite3.OperationalError:
            pass
        print(line + ("  " + " ".join(extras) if extras else ""))

        if n_books != 66:
            print(f"    !! expected 66 books", file=sys.stderr); ok = False
        if empties or bad:
            print(f"    !! empty/bad rows present", file=sys.stderr); ok = False
        conn.close()

    # Cross-translation spot checks
    print("\n  Spot checks (verses that must exist in every translation):")
    conns = {db.stem.replace("GreeneBible-", ""): sqlite3.connect(str(db)) for db in dbs}
    from bible_books import resolve_book
    for uid, ch, v in SPOT_CHECKS:
        b = resolve_book(uid)
        row = []
        for code, conn in conns.items():
            r = conn.execute(
                "SELECT text FROM verses WHERE book_ord=? AND chapter=? AND verse=? AND translation=?",
                (b, ch, v, code)).fetchone()
            row.append(f"{code}={'OK' if r and r[0].strip() else 'MISSING'}")
        status = "PASS" if all("OK" in x for x in row) else "FAIL"
        print(f"    {uid} {ch}:{v:<4d} {' | '.join(row)}  -> {status}")
        if status == "FAIL": ok = False

    # FTS search test on KJV
    print("\n  FTS5 search test (KJV):")
    k = conns.get("KJV")
    if k:
        rows = k.execute(
            """SELECT v.text FROM verses_fts f JOIN verses v ON v.id=f.rowid
               WHERE verses_fts MATCH 'love your enemies' LIMIT 3""").fetchall()
        for (t,) in rows:
            print(f"    hit: {t[:90]}")
        if not rows:
            print("    !! no FTS hits", file=sys.stderr); ok = False

    for c in conns.values():
        c.close()
    print("\nRESULT:", "ALL CHECKS PASSED" if ok else "VALIDATION FAILED")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    sys.path.insert(0, str(ROOT / "tools"))
    main()