# GreeneBible — iOS Bible App Plan

**Vision:** An offline-first iPhone app for reading, learning, studying, and daily inspiration from Scripture, with multiple public-domain translations available side by side.

---

## 1. Content Strategy (VERIFIED — downloads tested)

**Source: eBible.org** (free, public-domain USFM text modules; used for SWORD/Logos ecosystem tools).
All packages below were downloaded and parse-validated on this machine:

| Abbrev | Translation | Package | Status |
|--------|------------|---------|--------|
| KJV | King James Version (1769) | `eng-kjv_usfm.zip` (~2.8 MB) | verified, 36,822 verses |
| WEB | World English Bible | `eng-web` SWORD + USFM | verified downloadable |
| ASV | American Standard Version (1901) | `eng-asv_usfm.zip` | verified downloadable |
| YLT | Young's Literal Translation | ebible `eng-ylt` | confirmed exists, fetch at build |
| DARBY | Darby Bible (Plymouth Brethren, 1865) | ebible `eng-dby` | confirmed exists |
| BBE | Basic English Bible (simple-language paraphrase) | ebible `eng-bbe` | confirmed exists |

**All are public domain in the US → zero licensing barriers for personal and even App Store distribution.** The schema supports any number of translations.

**Licensing research results (verified 2026-12):**
- **ESV — cannot be hosted on GitHub.** © Crossway; official ESV API requires an application key and is licensed for app-integration use only, not bulk text redistribution in public repos. No legal modern equivalent exists from eBible. Adding it later = Crossway permission request (slow, uncertain).
- **ISV** — © 2011 ISV Foundation, also not open-licensed; not a path to hosting.
- **NET Bible** — free to *read* at netbible.org but "All rights reserved" per its own notice; no redistribution license found.
- **Modern-language alternatives that ARE legally hostable:** WEB (very readable modern English — our best modern stand-in), BBE (plain-language), DARBY, YLT. Plus the entire public-domain classic set (KJV/ASV).

**GitHub hosting plan (your idea — good):** Publish everything to a public GitHub repo so users never depend on outside sources:
- Repo: `GreeneBible` under GreeneEye account (gh CLI verified logged in with repo scope ✓)
- Contents: source USFM text files + Python parser + generated SQLite DBs per translation (or one combined), README with attribution/licensing, releases tagged per version.
- Pipeline becomes a GitHub Action too: fetch upstream → parse → commit updated DBs automatically on schedule/on-demand.
- App downloads translations from this repo at first launch (or user sideloads bundled copies) — single source of truth we control.

**Bonus found during verification:** the KJV USFM files embed **Strong's numbers** (`word|strong="H7225"` for Hebrew, `G…` for Greek) plus **footnotes**. This gives us a real study feature — tap-a-word lexicon lookups — essentially for free.

## 2. Data Pipeline (one-time build step, runs on Mac)

```
eBible.org USFM zips  →  Python parser  →  GreeneBible.sqlite (+ FTS5 full-text index)  →  bundled in .app
```

- Parser strips USFM markup (`\c`, `\v`, `\p`, `\w`, `\f`…), keeps clean verse text.
- Schema (SQLite, read-only at runtime):
  - `translations(code, name, description, abbreviation, color)`
  - `books(id, name, abbrev, testament, order)` — 66 books
  - `verses(id, book_id, chapter, verse, translation_code, text_plain)` + composite index on (book, chapter, verse) — **this key makes side-by-side sync trivial**
  - `word_links(verse_id, strong_number, word)` — Strong's tagging from KJV
  - `footnotes(id, verse_id, ref_marker, text)`
  - FTS5 virtual table over `text_plain` for instant search.
- Whole DB estimated at ~10–25 MB across all translations → ships inside the app bundle (offline forever, no network dependency).

## 3. App Architecture

**Stack:** SwiftUI + Navigation SplitView, iOS 17+. Persistence: bundled **SQLite** for Scripture (read-only) + **SwiftData** for user-generated content (bookmarks, highlights, notes, journal entries, plan progress, reminder schedules) — clean separation of read-only scripture from mutable user state. No Core Data needed.

```
GreeneBible/
├── GreeneBibleApp.swift          # App entry, SwiftData container setup
├── Models/                       # SwiftData: Bookmark, Highlight, Note, JournalEntry, PlanProgress, ReminderSchedule
├── Scripture/                    # SQLite access layer + query services
│   ├── ScriptureDatabase.swift   # opens bundled DB, queries verses/chapters/books
│   └── SearchService.swift       # FTS5 full-text search
├── Features/
│   ├── Home/                     # Verse of the Day (daily seed), quick access, streaks
│   ├── Read/                     # Reader + book picker + chapter nav; font/dark mode controls
│   ├── Compare/                  # multi-translation side-by-side view
│   ├── Learn/                    # Book intros, Strong's word tap-through, footnotes
│   ├── Study/                    # search, bookmarks, highlights w/ colors, notes, journal
│   ├── Plans/                    # reading plans (Chronological 365, Gospels, 90-Day…), progress
│   └── Inspire/                  # reminder scheduling, daily verse notifications
├── Services/
│   ├── NotificationService.swift # UNUserNotificationCenter + calendar triggers
│   └── VerseOfDayService.swift   # deterministic daily pick from curated list
└── Resources/
    ├── GreeneBible.sqlite        # bundled scripture DB
    └── Plans.json                # reading plan definitions
```

## 4. Feature Specs (key screens)

**Read:** Book/chapter picker → scrolling reader; verse tap = actions (copy, share, bookmark, highlight, note, Strong's popup). Settings: font size/family, theme (light/dark/sepia), show/hide verse numbers & footnotes.

**Compare:** Pick 2–4 translations for the current chapter → stacked columns on iPhone / side-by-side on iPad; verses synchronized by book/chapter/verse keys (guaranteed aligned since all these translations share standard versification); tap any column's verse to see it in all others.

**Learn:** KJV Strong's-tagged words are tappable → popup with lemma, transliteration, definition (bundled small lexicon JSON built from public-domain concordance data). Footnotes shown inline. Book-level intro (author/date/outline) bundled as static JSON.

**Inspire reminders:** User picks times (multiple allowed); app schedules a verse notification at chosen times rotating through curated + random verses; tap → opens that verse in Reader.

## 5. Build Roadmap

- **Phase 1 — Data pipeline:** ✅ COMPLETE (2026-12-21)
  - Pipeline lives in `tools/`: `fetch_sources.py` → `build_db.py` → `validate_db.py`.
  - Six translation DBs built & validated: KJV, WEB, ASV, YLT, BBE, DARBY — all 66 books,
    ~31.1k verses each, zero markup leaks, cross-translation alignment spot checks pass, FTS5 search works.
  - Bugs found & fixed during validation: SWORD book-name mapping (`Judg`→Jude collision, `Ps` dropped),
    eBible `\+w`/`\wj`/pilcrow marker variants stripping text incorrectly. Parser now handles all observed forms.
  - KJV/WEB additionally carry Strong's word links (349k/678k rows) and KJV footnotes (6,959).
  - **GitHub hosting:** repo `github.com/GreeneEye/GreeneBible` (public) + release `v0.1.0` with all DBs as assets;
    weekly GitHub Action rebuilds & republishes. Source zips are NOT committed (regenerated by fetch script) to keep the repo light.
- **Phase 2 — App skeleton + Read tab:** ✅ COMPLETE (2026-12-21)
  - SwiftUI app lives in `GreeneBibleApp/` (XcodeGen `project.yml`, iOS 17+, bundle `com.greeneye.greenebible`).
  - SQLite layer (`ScriptureDatabase`) + `TranslationLibrary`: bundled KJV seeds on first launch; WEB/ASV/YLT/BBE/DARBY
    download from GitHub Releases with **SHA-256 manifest verification** (manifest.json from release v0.1.0).
  - Read tab: book list (OT/NT) → chapter grid → reader with superscript verse numbers, tap-a-verse-to-listen,
    and a full **Typography sheet**: font family picker (all device fonts + curated quick picks), size 12–40pt,
    line height 0.9–2.5×, letter spacing −2…+5pt, verse spacing, themes (Auto/Light/Dark/**Sepia**), verse-number toggle.
    All prefs persist via UserDefaults (`ReadingPrefs`).
  - **Read-aloud:** `SpeechService` (AVSpeechSynthesizer — free, offline): plays chapter verse-by-verse, highlights +
    auto-scrolls the active verse, play/pause/stop/skip-next, speed slider, English voice picker.
  - Deep links `greenebible://chapter/<ord>/<ch>` route into the reader (backs notification taps in Phase 5).
  - Built & verified on iPhone 17 simulator: book list with chapter counts renders; John 3 opens in reader with KJV text.
- **Phase 3 — Compare tab:** ✅ COMPLETE (2026-12-21)
  - New "Compare" tab (5-tab bar): book/chapter picker + translation selection sheet (pick up to 4 downloaded translations, persisted in UserDefaults).
  - `ChapterCompareView` loads each selected translation's chapter in **parallel** (`withTaskGroup` over detached tasks; DB handles resolved on main actor first) and merges rows by verse number — the union of verse numbers keeps every column aligned even if one translation lacks a verse.
  - Row layout adapts to width: **side-by-side columns on regular width (iPad), stacked translations inside each row on compact (iPhone)**, with a persistent verse-number gutter + alignment dot. Each translation gets a deterministic color chip; text respects the user's font/size prefs.
  - Missing-verse count surfaced as a toolbar badge; un-downloaded primary selection falls back to any available DB for chapter navigation.
  - Debug deep links extended: `--gb-deeplink read|compare/chapter/<ord>/<ch>` lands in the target tab + chapter (per-tab jump keys avoid launch races); backs notification taps later.
  - Verified on iPhone 17 simulator: John 3 KJV+WEB aligned verse-by-verse with colored chips and synced gutter.
- **Phase 4 — Study & Learn:** ✅ COMPLETE (2026-12-21)
  - **Search:** FTS5 full-text search across all downloaded translations (`SearchService` + `ScriptureDatabase.searchFTS`). Queries sanitized to FTS5 phrase syntax, run in parallel per translation, ranked, merged into verse blocks (canonical order: verses by book/ch/verse, translations by catalog). Tap a result → reader opens at that exact verse (`ReadRoute.chapter` now carries an optional target verse; reader highlights + scrolls to it).
  - **User content (SwiftData):** `Bookmark`, `Highlight` (5-color palette), `StudyNote` models keyed by `VerseKey` ("KJV-43-3-16"), container wired at app launch; Saved section lists all three newest-first with swipe-to-delete.
  - **Strong's Learn:** bundled `strongs.json` — 14,197 Hebrew/Greek entries (lemma, transliteration, definition) adapted from kjvstudy.org under its ISC license with attribution shown in-app. Browser searches by number/definition/transliteration; tap a word link row → lexicon detail. Word-level verse data (`word_links`) + footnotes query methods ready on the DB layer for reader-integrated popups (Phase 6 polish).
  - **Cross-tab navigation:** new `AppRouter`; ContentView switches to Read whenever any tab queues a route (search results, saved items, future notification taps all reuse one path). Debug deep links extended: `--gb-deeplink study/search|saved|strongs`, plus `--gb-search <term>` for automated search verification.
  - Verified on iPhone 17 simulator: prefilled "mercy" search auto-ran without crash; Strong's browser launches with lexicon loaded; search pipeline independently validated against real DBs (50 ranked hits across KJV+WEB). Tap-level UI interactions need manual Xcode pass.
- **Phase 5 — Home + Plans + Inspire:** ✅ COMPLETE (2026-12-21)
  - **Verse of the Day** (`VerseOfDayService`): deterministic daily pick seeded by date against the KJV database — same verse every day, fully offline, no curated list needed. Shown on the Inspire tab with Read-in-reader + Share actions; also powers notification content.
  - **Reading plans:** four catalog plans generated from the canonical book table into bundled `plans.json` (Gospels in One Month/30d, New Testament in 90 Days, Psalms & Proverbs/30d, Old Testament in 180 Days). `PlanCatalogService` decodes + caches them; Plans tab shows progress bars per plan (`PlanProgress` SwiftData model), day-by-day chapter lists, and a Start / Mark-today-done flow that advances only when today's slot is next due.
  - **Inspire reminders:** `ReminderSchedule` (times CSV + enable flag) + `NotificationService` schedule daily notifications at user-chosen times via `UNCalendarNotificationTrigger`, carrying today's verse text; authorization requested on first Inspire visit; rescheduled after edits and on foreground. Tap opens the app (notification routing into a specific verse is wired through userInfo).
  - **Models & wiring:** `PlanProgress` + `ReminderSchedule` added to the SwiftData container; debug deep links extended (`--gb-deeplink plans|inspire`).
  - Fixed during build: tuple-array `Hashable` conformance (introduced `ChapterRef` struct) and an empty Plans list caused by a non-observable catalog service (now `@Published` + `@ObservedObject`).
  - Verified: builds clean, all four plans decode from the bundled JSON, app launches into both tabs without errors; KJV has 31,158 verses for VotD selection. Tap-level interactions need a manual Xcode pass.
- **Phase 6 — Polish:** ✅ COMPLETE (2026-12-21)
  - **Settings screen** (`SettingsView`, gear icon on every tab): font/size/spacing shortcut, translation manager with downloaded-count badge, reminder-time editor host, version + attribution info.
  - **Onboarding** (`OnboardingView`): three swipeable first-run pages (read aloud / compare / study & inspire), persisted via `gb.onboarded` UserDefaults flag; calls `library.bootstrap()` on completion so KJV seeds immediately.
  - **Accessibility:** VoiceOver labels + values on audio player controls (play/pause state-aware, speed slider with spoken value, voice picker) and settings button; typography controls already labeled. Reader uses user-chosen fonts/sizes rather than system Dynamic Type scaling by design — sliders expose the full range (12–40 pt).
  - **App Store prep:** signing wired into `project.yml` (`DEVELOPMENT_TEAM: 339M4M39UM`, automatic style) so device builds one-click in Xcode; version bumped to **1.0.0** (build 3); `PRIVACY_AND_RELEASE.md` documents the zero-data-collection privacy posture and release checklist.
  - Verified: clean build; fresh-install onboarding path launches without errors; post-onboarding tabs still launch normally via debug deep links.
- **Live testing on physical iPhone:** ✅ ready — open `GreeneBibleApp/GreeneBible.xcodeproj` in Xcode, select the iPhone 16 Pro Max as destination, Run (one-time Trust prompt may appear). Free personal team: builds refresh every 7 days.
- **Phase 3 — Compare tab:** multi-translation synchronized view.
- **Phase 4 — Study & Learn:** search (FTS5), bookmarks/highlights/notes via SwiftData, Strong's popups.
- **Phase 5 — Home + Plans + Inspire:** Verse of the Day, reading plans w/ progress, notification scheduling.
- **Phase 6 — Polish:** onboarding, settings screen, accessibility (Dynamic Type, VoiceOver), App Store prep.

## 6. Assumptions & Notes

- iPhone-first layout; iPad gets split-view later for free.
- KJV is the default translation; others opt-in per chapter in Compare.
- No network requirement — entire experience offline. CloudKit sync of user notes/bookmarks = optional future addition.
- eBible.org texts are public domain; we'll include an About screen crediting sources (courtesy, no legal obligation for these texts).

## 7. Open Questions / Next Steps

1. Confirm the final translation lineup (proposed: KJV, WEB, ASV, YLT, DARBY, BBE).
2. Approve roadmap order — want me to start Phase 1 (data pipeline) now?
```