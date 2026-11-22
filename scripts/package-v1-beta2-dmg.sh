#!/usr/bin/env bash
# Package signed Release build as V1.0.0-beta.2 personal beta DMG.
set -euo pipefail

export PATHATLAS_RELEASE_LABEL="beta.2"
export PATHATLAS_DMG_NAME="PathAtlas-1.0.0-beta.2-macOS-universal.dmg"

exec "$(dirname "$0")/package-dmg.sh"