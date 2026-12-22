#!/usr/bin/env python3
"""Fetch all GreeneBible source modules into data/sources/.

Sources (all public domain, verified 2026-12):
  KJV / WEB / ASV : eBible.org USFM packages (plain-text markup)
  YLT / BBE       : CrossWire SWORD zText packages (decoded via pysword at build time)
  DARBY           : CrossWire SWORD package, DistributionLicense=Public Domain

Idempotent: existing valid files are skipped unless --force.
Usage: python3 tools/fetch_sources.py [--force]
"""
import argparse
import hashlib
import sys
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "sources"

# (filename, url) — USFM zips must be extracted into their build dirs.
SOURCES = [
    ("eng-kjv_usfm.zip", "https://ebible.org/Scriptures/eng-kjv_usfm.zip", "kjvusfm"),
    ("eng-web_usfm.zip", "https://ebible.org/Scriptures/eng-web_usfm.zip", "webusfm"),
    ("asv_usfm.zip",     "https://ebible.org/Scriptures/eng-asv_usfm.zip", "asvusfm"),
    ("YLT.zip",          "https://www.crosswire.org/ftpmirror/pub/sword/raw/packages/YLT.zip", None),
    ("BBE.zip",          "https://www.crosswire.org/ftpmirror/pub/sword/raw/packages/BBE.zip", None),
    ("DARBY.zip",        "https://www.crosswire.org/ftpmirror/pub/sword/raw/packages/Darby.zip", None),
    # Language Bibles (all public domain, verified on ebible.org free-redistribution list).
    ("spaRV1909_usfm.zip", "https://ebible.org/Scriptures/spaRV1909_usfm.zip", "spav1909usfm"),   # ES Reina Valera 1909
    ("deu1912_usfm.zip",   "https://ebible.org/Scriptures/deu1912_usfm.zip",   "deluthusfm"),     # DE Luther Bible 1912
    ("fraLSG_usfm.zip",    "https://ebible.org/Scriptures/fraLSG_usfm.zip",    "fralsgusfm"),     # FR Louis Segond 1910
    ("ita1885_usfm.zip",   "https://ebible.org/Scriptures/ita1885_usfm.zip",   "itadiodatiusfm"), # IT Diodati 1885
]

UA = {"User-Agent": "GreeneBible/1.0 (bible data pipeline)"}


def download(url, dest, timeout=300):
    req = Request(url, headers=UA)
    with urlopen(req, timeout=timeout) as resp:
        data = resp.read()
    tmp = dest.with_suffix(dest.suffix + ".part")
    tmp.write_bytes(data)
    tmp.rename(dest)
    return len(data)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true", help="re-download even if file exists")
    args = ap.parse_args()

    SRC.mkdir(parents=True, exist_ok=True)
    ok = True
    manifest = []
    for filename, url, extract_to in SOURCES:
        dest = SRC / filename
        if dest.exists() and not args.force:
            size = dest.stat().st_size
            print(f"  [skip] {filename} ({size:,} bytes, exists)")
            manifest.append({"file": filename, "sha256": sha256(dest), "bytes": size})
        else:
            try:
                n = download(url, dest)
                print(f"  [get ] {filename}: {n:,} bytes")
                manifest.append({"file": filename, "sha256": sha256(dest), "bytes": n})
            except Exception as e:
                print(f"  [FAIL] {filename}: {e}", file=sys.stderr)
                ok = False
                continue

        # Extract USFM packages into their build directories.
        if extract_to:
            import zipfile
            outdir = SRC / extract_to
            missing = not outdir.is_dir() or len(list(outdir.glob("*.usfm"))) == 0 \
                or args.force
            if missing:
                with zipfile.ZipFile(dest) as zf:
                    # Only USFM files live in these packages; extract all.
                    members = [m for m in zf.namelist() if m.lower().endswith(".usfm")]
                    zf.extractall(outdir, members=members)
                usfm_count = len(list(outdir.glob("*.usfm")))
                print(f"  [unp] {filename} -> {extract_to}/ ({usfm_count} .usfm files)")

    (SRC / "MANIFEST.json").write_text(
        __import__("json").dumps({"sources": manifest}, indent=2) + "\n", encoding="utf-8"
    )
    if not ok:
        sys.exit(1)
    print(f"\nAll {len(SOURCES)} sources present in {SRC}")


if __name__ == "__main__":
    main()