#!/bin/bash
# Downloads the neural voice model pack into GreeneBible/Resources/VoiceModel/
# so it bundles with the app (zero-download Greene Voice for end users).
# The pack is gitignored (~139 MB); source of truth = GitHub release v0.2.0.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/GreeneBibleApp/GreeneBible/Resources/VoiceModel"
REL="https://github.com/GreeneEye/GreeneBible/releases/download/v0.2.0"

mkdir -p "$DEST"

echo "Fetching bundled Greene Voice model pack (release v0.2.0)..."
for f in model.int8.onnx voices.bin tokens.txt lexicon-en-us.txt; do
  echo "  -> $f"
  curl -sSL --max-time 600 "$REL/$f" -o "$DEST/$f.tmp" && mv "$DEST/$f.tmp" "$DEST/$f"
done

echo "Done. App now ships Greene Voice built in — no download step for users."