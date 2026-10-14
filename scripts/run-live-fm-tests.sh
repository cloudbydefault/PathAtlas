#!/usr/bin/env bash
# Opt-in live Apple Foundation Models tests (requires macOS 26+ and Apple Intelligence enabled).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
launchctl setenv PATHATLAS_LIVE_FM 1
cd "$ROOT"
xcodebuild -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath "$ROOT/build/DerivedData" \
  -only-testing:PathAtlasTests/FoundationModelsLiveTests \
  test
