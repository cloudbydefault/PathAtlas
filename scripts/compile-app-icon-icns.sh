#!/usr/bin/env bash
# Rebuilds AppIcon.icns from AppIcon.appiconset (Xcode sometimes emits a truncated .icns).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APPICONSET="${ROOT}/PathAtlas/Assets.xcassets/AppIcon.appiconset"

if [[ -n "${BUILT_PRODUCTS_DIR:-}" && -n "${WRAPPER_NAME:-}" ]]; then
  ICNS_OUT="${BUILT_PRODUCTS_DIR}/${WRAPPER_NAME}/Contents/Resources/AppIcon.icns"
else
  ICNS_OUT="${1:?Usage: compile-app-icon-icns.sh /path/to/PathAtlas.app/Contents/Resources/AppIcon.icns}"
fi

if [[ ! -d "$APPICONSET" ]]; then
  echo "compile-app-icon-icns: missing $APPICONSET" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir "${TMP}/AppIcon.iconset"
cp "${APPICONSET}"/*.png "${APPICONSET}/Contents.json" "${TMP}/AppIcon.iconset/"

iconutil -c icns "${TMP}/AppIcon.iconset" -o "${TMP}/AppIcon.icns"

DEC="${TMP}/decoded.iconset"
iconutil -c iconset "${TMP}/AppIcon.icns" -o "$DEC"
SLOT_COUNT="$(find "$DEC" -name '*.png' | wc -l | tr -d ' ')"
ICNS_BYTES="$(stat -f '%z' "${TMP}/AppIcon.icns")"

if [[ "$SLOT_COUNT" -lt 10 ]]; then
  echo "compile-app-icon-icns: expected 10 PNG slots, got ${SLOT_COUNT}" >&2
  exit 1
fi
if [[ "$ICNS_BYTES" -lt 200000 ]]; then
  echo "compile-app-icon-icns: rebuilt icns too small (${ICNS_BYTES} bytes)" >&2
  exit 1
fi

mkdir -p "$(dirname "$ICNS_OUT")"
cp "${TMP}/AppIcon.icns" "$ICNS_OUT"
RESOURCES_DIR="$(dirname "$ICNS_OUT")"
rm -f "${RESOURCES_DIR}/AppIcon-1024.png"
echo "compile-app-icon-icns: wrote ${ICNS_OUT} (${ICNS_BYTES} bytes, ${SLOT_COUNT} slots)"
