# GreeneBible

Open, offline-first Bible translation data for the **GreeneBible** iOS app —
published here so users never depend on outside sources for downloads.

## What's in this repo

- `tools/` — the Python pipeline that builds the databases from public-domain sources (fetch → parse → build → validate).
- `data/build/manifest.json` — checksums, verse counts, and sizes for every published database.
- `.github/workflows/rebuild-data.yml` — weekly + on-demand rebuild that publishes fresh databases as a GitHub Release.

**The translation databases themselves are distributed via GitHub Releases** (each is 8–34 MB; releases keep the repo light and give users stable, versioned download links):

→ `Releases` page on this repository — download `GreeneBible-{CODE}.sqlite` for any translation you want. The iOS app fetches from these release assets at first launch, so **users never depend on outside sources**.

## Translations

| Code | Translation | Notes |
|------|------------|-------|
| KJV  | King James Version (1769) | Strong's numbers + footnotes |
| WEB  | World English Bible | modern American English; Strong's |
| ASV  | American Standard Version (1901) | classic scholarly standard |
| YLT  | Young's Literal Translation (1862) | very literal |
| BBE  | The Bible in Basic English | plain-language |
| DARBY | Darby Bible (1865/1890) | literal; public domain - copy freely |

All texts are **public domain** and may be used, modified, and redistributed freely.

## Sources & attribution

- KJV / WEB / ASV USFM packages: [eBible.org](https://ebible.org/)
- YLT / BBE / Darby SWORD modules: [CrossWire Bible Society](https://www.crosswire.org/) mirror

Regenerate everything with:

```bash
pip install pysword
python3 tools/fetch_sources.py   # download source packages (idempotent)
python3 tools/build_db.py        # build data/build/*.sqlite + manifest.json
python3 tools/validate_db.py     # verify book coverage, alignment, FTS
```

## Database schema (per translation)

- `verses(book_ord, chapter, verse, translation, text)` — canonical 66-book ordering;
  `(book_ord, chapter, verse)` keys make cross-translation side-by-side display trivial.
- `word_links(verse_rowid, word, strong)` — Strong's-tagged words (KJV/WEB/ASV).
- `footnotes(verse_rowid, ref, text)` — KJV module footnotes.
- `verses_fts` — FTS5 index over verse text for instant search.

## License of the data

The Bible texts themselves are public domain. The tooling in `tools/` is MIT (see LICENSE).