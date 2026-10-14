#!/usr/bin/env bash
# Regenerates all AppIcon.appiconset sizes from AppIcon-1024.png
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICONSET="${ROOT}/PathAtlas/Assets.xcassets/AppIcon.appiconset"
SRC="${ROOT}/PathAtlas/Assets/AppIcon-1024.png"

if [[ ! -f "$SRC" ]]; then
  echo "ERROR: Missing source icon $SRC" >&2
  exit 1
fi

for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$SRC" --out "${ICONSET}/icon_${size}x${size}.png" >/dev/null
  dbl=$((size * 2))
  sips -z "$dbl" "$dbl" "$SRC" --out "${ICONSET}/icon_${size}x${size}@2x.png" >/dev/null
done

BRAND="${ROOT}/PathAtlas/Assets.xcassets/BrandMark.imageset"
mkdir -p "$BRAND"
cp "${ICONSET}/icon_128x128.png" "${BRAND}/brand128.png"
cp "${ICONSET}/icon_128x128@2x.png" "${BRAND}/brand256.png"

echo "Synced AppIcon sizes and BrandMark from AppIcon-1024.png"
