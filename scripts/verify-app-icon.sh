#!/usr/bin/env bash
# Verifies app icon configuration in source catalog and built .app bundle.
set -euo pipefail

APP="${1:?Usage: verify-app-icon.sh /path/to/PathAtlas.app}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICONSET="${ROOT}/PathAtlas/Assets.xcassets/AppIcon.appiconset"

echo "==> Source catalog: AppIcon.appiconset"
MISSING=0
SRC_1024="${ROOT}/PathAtlas/Assets/AppIcon-1024.png"
if [[ ! -f "$SRC_1024" ]]; then
  echo "  MISSING: AppIcon-1024.png (source at PathAtlas/Assets/)" >&2
  MISSING=1
fi
for f in icon_512x512@2x.png icon_32x32@2x.png icon_16x16@2x.png; do
  if [[ ! -f "${ICONSET}/${f}" ]]; then
    echo "  MISSING: ${f}" >&2
    MISSING=1
  fi
done
if [[ "$MISSING" -eq 0 ]]; then
  echo "  Required PNG slots: OK"
fi

if ! grep -q 'INFOPLIST_KEY_CFBundleIconName' "${ROOT}/project.yml" 2>/dev/null; then
  echo "  WARN: project.yml should set INFOPLIST_KEY_CFBundleIconName" >&2
fi

echo "==> Built bundle: $APP"
INFO="${APP}/Contents/Info.plist"
ICNS="${APP}/Contents/Resources/AppIcon.icns"
ASSETS="${APP}/Contents/Resources/Assets.car"

if [[ ! -f "$INFO" ]]; then
  echo "  ERROR: Info.plist missing" >&2
  exit 1
fi

ICON_NAME="$(plutil -extract CFBundleIconName raw "$INFO" 2>/dev/null || echo "")"
ICON_FILE="$(plutil -extract CFBundleIconFile raw "$INFO" 2>/dev/null || echo "")"
echo "  CFBundleIconName: ${ICON_NAME:-(unset)}"
echo "  CFBundleIconFile: ${ICON_FILE:-(unset)}"

if [[ "$ICON_NAME" != "AppIcon" ]]; then
  echo "  ERROR: CFBundleIconName should be AppIcon" >&2
  exit 1
fi

if [[ ! -f "$ICNS" ]]; then
  echo "  ERROR: AppIcon.icns missing in Resources" >&2
  exit 1
fi
echo "  AppIcon.icns: $(stat -f '%z bytes, modified %Sm' -t '%Y-%m-%d %H:%M:%S' "$ICNS")"

if [[ -f "$ASSETS" ]]; then
  echo "  Assets.car: $(stat -f '%z bytes' "$ASSETS")"
else
  echo "  WARN: Assets.car not found" >&2
fi

echo "  Bundle identity: $(plutil -extract CFBundleIdentifier raw "$INFO" 2>/dev/null || echo unknown)"

if command -v iconutil >/dev/null 2>&1; then
  TMPICON="$(mktemp -d)"
  if iconutil -c iconset "$ICNS" -o "${TMPICON}/probe.iconset" 2>/dev/null; then
    echo "  AppIcon.icns structure: valid (iconutil)"
    rm -rf "$TMPICON"
  else
    echo "  WARN: iconutil could not decode AppIcon.icns" >&2
    rm -rf "$TMPICON"
  fi
fi

TMPICONSET="$(mktemp -d)"
if iconutil -c iconset "$ICNS" -o "${TMPICONSET}/probe.iconset" 2>/dev/null; then
  SAMPLE="${TMPICONSET}/probe.iconset/icon_256x256.png"
  if [[ -f "$SAMPLE" ]]; then
    # Sample corner pixels: non-blank artwork should not be uniform white/transparent at center.
    CENTER="$(sips -c 1 1 -p 128 128 "$SAMPLE" --out /tmp/pa-icon-center.png 2>/dev/null && md5 -q /tmp/pa-icon-center.png || echo missing)"
    echo "  Decoded 256px slot center pixel hash: ${CENTER}"
  fi
fi
rm -rf "$TMPICONSET"

WORKSPACE_ICON="$(/usr/bin/python3 -c "import AppKit; i=AppKit.NSWorkspace.shared.iconForFile_('${APP}'); print(int(i.size().width))" 2>/dev/null || echo 0)"
if [[ "${WORKSPACE_ICON:-0}" -gt 0 ]]; then
  echo "  NSWorkspace.icon(forFile:): ${WORKSPACE_ICON}px (GUI session; may lag until Dock/Finder refresh)"
else
  echo "  NOTE: NSWorkspace icon check skipped (headless or no GUI session). Validate in Finder/Dock manually." >&2
fi

echo ""
echo "==> If Finder shows the correct icon but Dock does not:"
echo "  1. Quit PathAtlas"
echo "  2. Remove PathAtlas from the Dock (if pinned)"
echo "  3. Run: killall Dock"
echo "  4. Launch via: open -n \"$APP\""
echo "  (macOS caches Dock icons separately from the bundle.)"
