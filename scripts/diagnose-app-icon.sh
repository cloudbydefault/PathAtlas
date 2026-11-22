#!/usr/bin/env bash
# Deep icon diagnostics for a built PathAtlas.app (run on your Mac with GUI for NSWorkspace).
set -euo pipefail

APP="${1:-$(cd "$(dirname "$0")/.." && pwd)/build/DerivedData/Build/Products/Debug/PathAtlas.app}"
SRC="$(cd "$(dirname "$0")/.." && pwd)/PathAtlas/Assets/AppIcon-1024.png"
INFO="${APP}/Contents/Info.plist"
ICNS="${APP}/Contents/Resources/AppIcon.icns"

echo "==> PathAtlas icon diagnosis"
echo "    App: ${APP}"
echo ""

if [[ ! -d "$APP" ]]; then
  echo "ERROR: App bundle not found." >&2
  exit 1
fi

echo "==> Info.plist"
plutil -extract CFBundleIdentifier raw "$INFO" 2>/dev/null | xargs -I{} echo "  CFBundleIdentifier: {}"
plutil -extract CFBundleIconName raw "$INFO" 2>/dev/null | xargs -I{} echo "  CFBundleIconName: {}" || echo "  CFBundleIconName: (unset)"
plutil -extract CFBundleIconFile raw "$INFO" 2>/dev/null | xargs -I{} echo "  CFBundleIconFile: {}" || echo "  CFBundleIconFile: (unset)"
echo ""

echo "==> Resources"
ls -la "${APP}/Contents/Resources/" | rg 'AppIcon|Assets\.car' || true
if [[ -f "${APP}/Contents/Resources/AppIcon-1024.png" ]]; then
  echo "  WARN: AppIcon-1024.png should not be copied into the app bundle (reference only)."
fi
echo ""

echo "==> AppIcon.icns decode"
if [[ ! -f "$ICNS" ]]; then
  echo "  ERROR: missing AppIcon.icns" >&2
  exit 1
fi
TMP="$(mktemp -d)"
iconutil -c iconset "$ICNS" -o "${TMP}/decoded.iconset" 2>/dev/null || true
SLOTS="$(find "${TMP}/decoded.iconset" -name '*.png' 2>/dev/null | wc -l | tr -d ' ')"
BYTES="$(stat -f '%z' "$ICNS")"
echo "  Size: ${BYTES} bytes"
echo "  Decoded PNG slots: ${SLOTS} (expect 10)"
if [[ "$SLOTS" -lt 10 || "$BYTES" -lt 200000 ]]; then
  echo "  PROBLEM: Truncated .icns — Finder/Dock often show a blank icon."
  echo "  Fix: rebuild with scripts/compile-app-icon-icns.sh or run ./scripts/run-app.sh"
else
  echo "  OK: Full icon size ladder present."
fi
echo ""

echo "==> Duplicate bundle registrations (same identifier)"
BID="$(plutil -extract CFBundleIdentifier raw "$INFO")"
mdfind "kMDItemCFBundleIdentifier == '${BID}'" 2>/dev/null | while read -r p; do
  echo "  $p"
done
echo ""

echo "==> NSImage from bundled AppIcon.icns"
swift -e '
import AppKit
let app = "'"$APP"'"
let bundle = Bundle(path: app)!
if let icns = bundle.url(forResource: "AppIcon", withExtension: "icns"),
   let img = NSImage(contentsOf: icns) {
  let mw = img.representations.map { Int($0.pixelsWide) }.max() ?? 0
  print("  From .icns: reps", img.representations.count, "maxWidth", mw)
} else { print("  PROBLEM: could not load AppIcon.icns from bundle") }
' 2>/dev/null || true

echo ""
echo "==> NSWorkspace.icon(forFile:) [requires GUI login session]"
swift -e '
import AppKit
let app = "'"$APP"'"
let icon = NSWorkspace.shared.icon(forFile: app)
print("  Returned size:", icon.size)
print("  Representations:", icon.representations.count)
var maxW = 0
for r in icon.representations { maxW = max(maxW, Int(r.pixelsWide)) }
print("  Max representation width:", maxW, "px")
if maxW < 512 {
  print("  PROBLEM: Workspace icon lacks large representations (often looks blank in Finder/Dock).")
} else {
  print("  OK: Large representations available (still confirm visually in Finder).")
}
' 2>/dev/null || echo "  (skipped — run this script in Terminal.app, not a headless session)"

echo ""
echo "==> Runtime Dock icon (while app is running)"
echo "  PathAtlas sets NSApplication.applicationIconImage from bundled AppIcon.icns via AppIconRegistration."
echo "  If Dock is blank but Finder is correct, quit the app and relaunch after a successful build."
rm -rf "$TMP"

echo ""
echo "==> Re-register this bundle with Launch Services"
echo "  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R -trusted \"$APP\""
echo ""
echo "==> If Dock still shows old artwork after a fixed build:"
echo "  Quit PathAtlas, remove from Dock if pinned, then: killall Dock"
