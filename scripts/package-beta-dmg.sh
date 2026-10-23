#!/usr/bin/env bash
# Package signed Release build as the public beta DMG (universal, fixed filename).
set -euo pipefail

export PATHATLAS_RELEASE_LABEL="beta.1"
export PATHATLAS_DMG_NAME="PathAtlas-0.8.0-beta.1-macOS-universal.dmg"

exec "$(dirname "$0")/package-dmg.sh"
