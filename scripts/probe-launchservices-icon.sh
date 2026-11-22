#!/usr/bin/env bash
# Copies a built .app with a diagnostic bundle id to isolate Launch Services icon caching.
set -euo pipefail

SRC_APP="${1:?Usage: probe-launchservices-icon.sh /path/to/PathAtlas.app}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROBE_DIR="${ROOT}/build/icon-probe"
PROBE_APP="${PROBE_DIR}/PathAtlas-IconProbe.app"
PROBE_ID="com.pathatlas.app.iconprobe"

rm -rf "$PROBE_APP"
mkdir -p "$PROBE_DIR"
ditto "$SRC_APP" "$PROBE_APP"

INFO="${PROBE_APP}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${PROBE_ID}" "$INFO" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string ${PROBE_ID}" "$INFO"
/usr/libexec/PlistBuddy -c "Set :CFBundleName PathAtlas-IconProbe" "$INFO"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName PathAtlas Icon Probe" "$INFO"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f -R -trusted "$PROBE_APP" >/dev/null 2>&1 || true
fi

echo "==> Icon probe bundle"
echo "    ${PROBE_APP}"
echo "    CFBundleIdentifier: ${PROBE_ID}"
echo ""
echo "Open in Finder and compare icon with the source app:"
echo "  open \"${PROBE_DIR}\""
echo ""
echo "NSWorkspace probe:"
swift -e '
import AppKit
let p = "'"$PROBE_APP"'"
let i = NSWorkspace.shared.icon(forFile: p)
let mw = i.representations.map { Int($0.pixelsWide) }.max() ?? 0
print("  representations:", i.representations.count, "maxWidth:", mw)
if mw < 512 { print("  PROBLEM: probe bundle still resolves a generic/small icon.") }
else { print("  OK: probe bundle resolves large icon art.") }
' 2>/dev/null || echo "  (run in GUI Terminal for NSWorkspace)"