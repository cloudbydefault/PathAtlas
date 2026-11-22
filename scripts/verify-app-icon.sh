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
if [[ -f "$SRC_1024" ]]; then
  SRC_W="$(sips -g pixelWidth "$SRC_1024" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
  SRC_H="$(sips -g pixelHeight "$SRC_1024" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
  echo "  Source AppIcon-1024.png: ${SRC_W}×${SRC_H}"
  if [[ "$SRC_W" != "1024" || "$SRC_H" != "1024" ]]; then
    echo "  ERROR: Source icon must be 1024×1024" >&2
    exit 1
  fi
  SRC_REF_HASH="$(md5 -q "$SRC_1024")"
  echo "  Source MD5: ${SRC_REF_HASH}"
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
ICNS_BYTES="$(stat -f '%z' "$ICNS")"
echo "  AppIcon.icns: ${ICNS_BYTES} bytes, modified $(stat -f '%Sm' -t '%Y-%m-%d %H:%M:%S' "$ICNS")"

if ls "${APP}/Contents/Resources"/AppIcon-1024*.png >/dev/null 2>&1; then
  echo "  ERROR: AppIcon-1024*.png must not be copied into the app bundle" >&2
  exit 1
fi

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
  SLOT_COUNT="$(find "${TMPICONSET}/probe.iconset" -name '*.png' | wc -l | tr -d ' ')"
  echo "  Decoded .icns PNG slots: ${SLOT_COUNT} (expect 10)"
  if [[ "$SLOT_COUNT" -lt 10 ]]; then
    echo "  ERROR: Truncated AppIcon.icns — macOS will show a blank/generic icon" >&2
    exit 1
  fi
  if [[ "$ICNS_BYTES" -lt 200000 ]]; then
    echo "  ERROR: AppIcon.icns too small (${ICNS_BYTES} bytes) — expected full size ladder" >&2
    exit 1
  fi
  SAMPLE="${TMPICONSET}/probe.iconset/icon_256x256.png"
  BUILT_512="${TMPICONSET}/probe.iconset/icon_512x512@2x.png"
  if [[ -f "$SAMPLE" ]]; then
    CENTER="$(sips -c 1 1 -p 128 128 "$SAMPLE" --out /tmp/pa-icon-center.png 2>/dev/null && md5 -q /tmp/pa-icon-center.png || echo missing)"
    echo "  Decoded 256px slot center pixel hash: ${CENTER}"
  fi
    if [[ -f "$BUILT_512" ]]; then
    BUILT_HASH="$(md5 -q "$BUILT_512" 2>/dev/null || echo missing)"
    echo "  Built 1024px slot MD5 (from .icns): ${BUILT_HASH}"
    if [[ -f "${ICONSET}/icon_512x512@2x.png" ]]; then
      CAT_HASH="$(md5 -q "${ICONSET}/icon_512x512@2x.png")"
      echo "  Catalog icon_512x512@2x.png MD5: ${CAT_HASH}"
      if [[ "$CAT_HASH" == "$BUILT_HASH" ]]; then
        echo "  Catalog vs .icns 1024px slot: byte-identical"
      else
        echo "  NOTE: iconutil may re-encode PNGs inside .icns (MD5 can differ from catalog PNG)."
      fi
    fi
    if command -v python3 >/dev/null && python3 -c "import PIL" 2>/dev/null; then
      if python3 "${ROOT}/scripts/icon-visible-artwork-check.py" "$BUILT_512" "${TMPICONSET}/probe.iconset/icon_256x256.png" 2>&1; then
        echo "  Visible artwork check: OK (non-blank center, sufficient opaque pixels)"
      else
        echo "  ERROR: Bundled icon PNGs look blank to Icon Services" >&2
        exit 1
      fi
    else
      HAS_ALPHA="$(sips -g hasAlpha "$BUILT_512" 2>/dev/null | awk '/hasAlpha/{print $2}')"
      if [[ "$HAS_ALPHA" == "yes" ]]; then
        echo "  WARN: 1024px slot still has alpha — run sync-app-icon.sh (FlattenAppIcon.swift)" >&2
      else
        echo "  Visible artwork check: 1024px slot is opaque (Pillow not installed; limited check)"
      fi
    fi
  fi
  FROM_ICNS="$(swift -e 'import AppKit; let u=URL(fileURLWithPath:"'"$ICNS"'"); guard let img=NSImage(contentsOf:u) else { print(0); exit(0) }; print(img.representations.map{Int($0.pixelsWide)}.max() ?? 0)' 2>/dev/null || echo 0)"
  echo "  NSImage(contentsOf: AppIcon.icns) max width: ${FROM_ICNS}px"
  if [[ "${FROM_ICNS:-0}" -lt 256 ]]; then
    echo "  ERROR: AppIcon.icns does not decode to multi-resolution artwork" >&2
    exit 1
  fi
fi
rm -rf "$TMPICONSET"

BID="$(plutil -extract CFBundleIdentifier raw "$INFO" 2>/dev/null || echo "")"
DUP_COUNT="$(mdfind "kMDItemCFBundleIdentifier == '${BID}'" 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$DUP_COUNT" -gt 1 ]]; then
  echo "  WARN: ${DUP_COUNT} bundles share CFBundleIdentifier ${BID} — Finder/Dock may show the wrong icon:"
  mdfind "kMDItemCFBundleIdentifier == '${BID}'" 2>/dev/null | sed 's/^/    /'
  echo "  Prefer the build you are testing; consider renaming/removing stale installs (e.g. /Applications/PathAtlas.app 0.8.x)."
fi

WS_MAX_W="$(swift -e 'import AppKit; let i=NSWorkspace.shared.icon(forFile: "'"$APP"'"); var m=0; for r in i.representations { m=max(m,Int(r.pixelsWide)) }; print(m)' 2>/dev/null || echo 0)"
if [[ "${WS_MAX_W:-0}" -ge 512 ]]; then
  echo "  NSWorkspace max representation width: ${WS_MAX_W}px (renderable artwork present)"
elif [[ "${WS_MAX_W:-0}" -gt 0 ]]; then
  echo "  ERROR: NSWorkspace icon lacks large representations (max ${WS_MAX_W}px) — likely blank in Finder/Dock" >&2
  exit 1
else
  echo "  NOTE: NSWorkspace check skipped (no GUI). Run scripts/diagnose-app-icon.sh in Terminal.app." >&2
fi

echo ""
echo "==> Automated checks passed: resources, plist, decodable artwork, NSWorkspace width."
echo "    Visual check still required: Finder icon, Dock while running, Cmd-Tab switcher."
echo "    Use: scripts/probe-launchservices-icon.sh \"$APP\""
echo ""
echo "==> If Finder shows the correct icon but Dock does not (while app is open):"
echo "  1. Quit PathAtlas"
echo "  2. Remove PathAtlas from the Dock (if pinned)"
echo "  3. Run: killall Dock"
echo "  4. Launch via: open -n \"$APP\""
echo "  (macOS caches Dock icons separately from the bundle.)"
