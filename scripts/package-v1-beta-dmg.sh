#!/usr/bin/env bash
# Package signed Release build as V1 personal beta DMG (does not alter v0.8.0-beta.1 packaging).
set -euo pipefail

export PATHATLAS_RELEASE_LABEL="beta.1"
export PATHATLAS_DMG_NAME="PathAtlas-1.0.0-beta.1-macOS-universal.dmg"

exec "$(dirname "$0")/package-dmg.sh"