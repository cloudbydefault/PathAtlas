#!/usr/bin/env bash
# Package signed Release .app into dist/PathAtlas-<version>-rc1.dmg
set -euo pipefail

source "$(dirname "$0")/release-common.sh"

if [[ ! -d "$APP_RELEASE" ]]; then
  echo "ERROR: Release app missing. Run ./scripts/build-release.sh first." >&2
  exit 1
fi

if ! codesign --verify --deep --strict "$APP_RELEASE" >/dev/null 2>&1; then
  echo "ERROR: Release app is not properly signed." >&2
  exit 1
fi

STAGING="${DIST_DIR}/.dmg-staging-${MARKETING_VERSION}-${RELEASE_LABEL}"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"
CHECKSUM_PATH="${DMG_PATH}.sha256"

rm -rf "$STAGING"
mkdir -p "$STAGING" "$DIST_DIR"

echo "==> Staging DMG contents"
ditto "$APP_RELEASE" "${STAGING}/PathAtlas.app"
ln -sf /Applications "${STAGING}/Applications"

echo "==> Creating ${DMG_PATH}"
rm -f "$DMG_PATH"
hdiutil create \
  -volname "PathAtlas ${MARKETING_VERSION} ${RELEASE_LABEL}" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

rm -rf "$STAGING"

echo "==> Mount test"
MOUNT_OUT="$(hdiutil attach "$DMG_PATH" -nobrowse -readonly)"
# Volume name may contain spaces (e.g. "PathAtlas 0.8.0 rc1"); do not use awk field 3.
MOUNT_POINT="$(printf '%s\n' "$MOUNT_OUT" | grep -E '/Volumes/' | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)"
if [[ -z "$MOUNT_POINT" || ! -d "$MOUNT_POINT" ]]; then
  echo "ERROR: Could not determine DMG mount point" >&2
  printf '%s\n' "$MOUNT_OUT" >&2
  exit 1
fi
if [[ -d "${MOUNT_POINT}/PathAtlas.app" ]]; then
  codesign --verify --deep --strict "${MOUNT_POINT}/PathAtlas.app" >/dev/null 2>&1 && echo "  DMG app signature: OK"
  ls -la "$MOUNT_POINT"
else
  echo "ERROR: DMG missing PathAtlas.app" >&2
  hdiutil detach "$MOUNT_POINT" 2>/dev/null || true
  exit 1
fi
hdiutil detach "$MOUNT_POINT" >/dev/null 2>&1 || true

shasum -a 256 "$DMG_PATH" | tee "$CHECKSUM_PATH"

echo ""
echo "SUCCESS: DMG packaged"
echo "  Path:     ${DMG_PATH}"
echo "  Checksum: ${CHECKSUM_PATH}"
