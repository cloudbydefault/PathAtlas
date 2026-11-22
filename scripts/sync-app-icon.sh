#!/usr/bin/env bash
# Regenerates all AppIcon.appiconset sizes + BrandMark from the canonical master only:
#   PathAtlas/Assets/AppIcon-1024.png
# (Does not read PathAtlas-NewIcon.png or other root-level drop-ins — copy into AppIcon-1024.png first.)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICONSET="${ROOT}/PathAtlas/Assets.xcassets/AppIcon.appiconset"
SRC="${ROOT}/PathAtlas/Assets/AppIcon-1024.png"

if [[ ! -f "$SRC" ]]; then
  echo "ERROR: Missing source icon $SRC" >&2
  exit 1
fi

WIDTH="$(sips -g pixelWidth "$SRC" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
HEIGHT="$(sips -g pixelHeight "$SRC" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
if [[ "$WIDTH" != "1024" || "$HEIGHT" != "1024" ]]; then
  echo "ERROR: AppIcon-1024.png must be 1024×1024 (got ${WIDTH}×${HEIGHT})" >&2
  exit 1
fi

WORK="$(mktemp -t pathatlas-icon-flat.XXXXXX.png)"
trap 'rm -f "$WORK"' EXIT
swift "${ROOT}/scripts/FlattenAppIcon.swift" "$SRC" "$WORK"

for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$WORK" --out "${ICONSET}/icon_${size}x${size}.png" >/dev/null
  dbl=$((size * 2))
  sips -z "$dbl" "$dbl" "$WORK" --out "${ICONSET}/icon_${size}x${size}@2x.png" >/dev/null
done
BRAND="${ROOT}/PathAtlas/Assets.xcassets/BrandMark.imageset"
mkdir -p "$BRAND"
cp "${ICONSET}/icon_128x128.png" "${BRAND}/brand128.png"
cp "${ICONSET}/icon_128x128@2x.png" "${BRAND}/brand256.png"

echo "Synced AppIcon sizes and BrandMark from AppIcon-1024.png"
