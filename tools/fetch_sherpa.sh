#!/bin/bash
# Fetches the vendored neural-voice binaries for GreeneBible's local
# SherpaOnnx SPM package (gitignored to keep the repo lean).
# Run from anywhere; installs into GreeneBibleApp/SherpaOnnxLocal/Binary/.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/GreeneBibleApp/SherpaOnnxLocal/Binary"
mkdir -p "$BIN"

echo 'Fetching sherpa-onnx v2.0.4 iOS static xcframework...'
curl -sSL --max-time 600 \
  'https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/sherpa-onnx-v2.0.4-ios-static.xcframework.zip' \
  -o /tmp/sherpa-ios.zip
rm -rf "$BIN/sherpa-onnx.xcframework" /tmp/sherpa_extract
python3 -m zipfile -e /tmp/sherpa-ios.zip /tmp/sherpa_extract
mv /tmp/sherpa_extract/sherpa-onnx.xcframework "$BIN/"

echo 'Fetching onnxruntime v1.28.2 iOS static xcframework...'
curl -sSL --max-time 600 \
  'https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip' \
  -o /tmp/ort-ios.zip
rm -rf "$BIN/onnxruntime.xcframework" /tmp/ort_extract
python3 -m zipfile -e /tmp/ort-ios.zip /tmp/ort_extract
mv /tmp/ort_extract/onnxruntime.xcframework "$BIN/"

echo 'Done. Run xcodegen && xcodebuild to build GreeneBible.'
