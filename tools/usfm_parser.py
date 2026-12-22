#!/usr/bin/env python3
"""Parse eBible USFM files into clean verse records.

USFM markers handled: \\id (book id), \\c N (chapter), \\v N (verse),
paragraph markers, \\w word|strong="H1234"\\w* (Strong's-tagged words),
\\f + ... \\fr ref \\ft text ... \\f* (footnotes).

Returns per-verse: (book_usfm_id, chapter, verse, clean_text, [ (word, strong), ... ], [ (fn_ref, fn_text), ... ])
"""
import re
from dataclasses import dataclass, field
from typing import List, Optional, Tuple


@dataclass
class VerseRecord:
    book_id: str          # raw USFM id as seen in file (e.g. "GEN")
    chapter: int
    verse: int
    text: str             # clean plain text
    words: List[Tuple[str, str]] = field(default_factory=list)   # (word, strong) when present
    footnotes: List[Tuple[str, str]] = field(default_factory=list)  # (ref, text)


# Strip order matters: handle tagged constructs first.
# Some eBible KJV variants prefix markers with '+', e.g. \+w ... \+w*, \+add ... \+nd*.
STRONG_RE = re.compile(r'\\[+]?w(?![A-Za-z])\s*(.*?)\|strong="([A-Z0-9]+)"\\[+]?w\*')
PLAIN_W_RE = re.compile(r'\\[+]?w(?![A-Za-z])\s*(.*?)\\[+]?w\*')
FOOTNOTE_BLOCK_RE = re.compile(r'\\f\s*\+(.*?)\\f\*', re.S)
FOOTNOTE_REF_RE = re.compile(r'\\fr\s+([^ ]+)')
FOOTNOTE_TEXT_RE = re.compile(r'\\ft\s+(.*?)(?:\\f\*|$)', re.S)
CHAPTER_RE = re.compile(r'^\\c\s+(\d+)\s*$')
VERSE_RE = re.compile(r'^\\v\s+(\d+)\s*(.*)$')
BOOK_ID_RE = re.compile(r'^\\id\s+(\S+)\s*(.*)$')
# Cross-reference blocks: \x <letter?> ...content with nested markers... \x*
# (LSG style "\x p \xo 1.16 \xt Col 2:10.\x*", DIOD style "\x * \xo 1:16 \xk ...").
# Remove the whole block INCLUDING its reference content — it is not scripture text.
XREF_BLOCK_RE = re.compile(r'\\x[^\\\n]*(?:\\[a-zA-Z][^\\\n]*)*?\\x\*')

# Generic marker lines to drop entirely (chapter titles, headings, TOC)
DROP_LINE_MARKERS = ("\\toc", "\\mt", "\\h ", "\\h\\s", "\\ho", "\\ior", "\\ip", "\\p")


def clean_inline(text: str, words_out: Optional[List[Tuple[str, str]]] = None) -> str:
    """Remove USFM inline markup from text. If words_out given, capture (word, strong)."""
    # Cross-reference blocks must go first: their content ("Col 2:10.", "pienezza")
    # would otherwise survive as plain scripture text after marker-token stripping.
    text = XREF_BLOCK_RE.sub('', text)

    def _strong_sub(m):
        if words_out is not None:
            word = m.group(1).strip()
            strong = m.group(2)
            if word:
                words_out.append((word, strong))
        return m.group(1)

    text = STRONG_RE.sub(_strong_sub, text)
    # remaining \\w ... \\w* without strong attributes
    def _plain_sub(m):
        w = m.group(1).strip()
        if words_out is not None and w:
            words_out.append((w, ""))
        return w

    text = PLAIN_W_RE.sub(_plain_sub, text)
    # Other known inline tags: remove the marker token only, never the text after it.
    # (A previous generic regex swallowed everything following a stray marker.)
    for tag in ("add", "del", "wk", "em", "bd", "it", "sup", "ord", "figs",
                "qt-s", "qt-e", "tr", "ty", "wj"):
        text = re.sub(r'\\[+]?' + tag + r'[0-9-]*\*?', '', text)
    # Generic safety net: strip any remaining marker TOKENS (backslash + letters,
    # optional '*', no argument-swallowing) so stray markers can't eat text.
    text = re.sub(r'\\[+]?[a-zA-Z][a-zA-Z0-9-]*\*?', '', text)
    # eBible files use inline pilcrow paragraph markers; drop them.
    text = text.replace(chr(0x00B6), ' ')
    # collapse whitespace
    text = re.sub(r'\s+', ' ', text).strip()
    return text


def extract_footnotes(text: str):
    """Extract footnote blocks (ref, text) and return text without them."""
    fns = []
    def _sub(m):
        block = m.group(1)
        ref_m = FOOTNOTE_REF_RE.search(block)
        ft_m = FOOTNOTE_TEXT_RE.search(block)
        ref = ref_m.group(1).strip() if ref_m else ""
        fn_text = ft_m.group(1).strip() if ft_m else ""
        if fn_text:
            fns.append((ref, re.sub(r'\s+', ' ', fn_text)))
        return ''
    stripped = FOOTNOTE_BLOCK_RE.sub(_sub, text)
    return stripped, fns


def parse_usfm_file(path):
    """Yield VerseRecords from one USFM file."""
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()

    book_id = None
    chapter = 0
    current_verse_num = None
    buffer_lines = []
    records = []

    def flush():
        nonlocal current_verse_num, buffer_lines
        if current_verse_num is not None and buffer_lines:
            raw = ' '.join(l.strip() for l in buffer_lines)
            stripped, fns = extract_footnotes(raw)
            words = []
            clean_text = clean_inline(stripped, words_out=words)
            if clean_text:
                records.append(VerseRecord(book_id, chapter, current_verse_num,
                                           clean_text, words, fns))
        buffer_lines = []

    for line in lines:
        stripped_line = line.strip()
        if not stripped_line:
            continue

        m = BOOK_ID_RE.match(stripped_line)
        if m:
            flush()
            book_id = m.group(1)
            continue

        if CHAPTER_RE.match(stripped_line):
            flush()
            chapter = int(CHAPTER_RE.match(stripped_line).group(1))
            continue

        m = VERSE_RE.match(stripped_line)
        if m:
            flush()
            current_verse_num = int(m.group(1))
            rest = m.group(2).strip()
            if rest:
                buffer_lines.append(rest)
            continue

        # drop heading/TOC lines and other standalone markers with no content
        skip = any(stripped_line.startswith(d) for d in DROP_LINE_MARKERS)
        if stripped_line.startswith('\\') and not buffer_lines:
            if skip:
                continue
            # e.g. \p alone — paragraph start inside a verse: ignore marker, keep going
            if stripped_line in ('\\p', '\\s', '\\s1', '\\s2', '\\b', '\\q'):
                continue

        # \r rubrics are editorial notes ("V. 19-28: cf. Lu 3:15-18…"), never
        # scripture — drop them even when a verse is open (LSG style).
        if stripped_line.startswith('\\r ') or stripped_line.startswith('\\r\t'):
            continue

        buffer_lines.append(stripped_line)

    flush()
    return book_id, records


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1:
        bid, recs = parse_usfm_file(sys.argv[1])
        print(bid, len(recs), "verses")
        for r in recs[:3]:
            print(f"  {r.book_id} {r.chapter}:{r.verse}: {r.text[:80]}")