#!/usr/bin/env bash
# Capture real PathAtlas UI screenshots using isolated demo storage (macOS GUI + Accessibility).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BETA_REPO="${ROOT}/../PathAtlas-Beta"
OUT="${BETA_REPO}/screenshots"
APP="${PATHATLAS_APP:-${HOME}/Applications/PathAtlas.app}"
EXEC="${APP}/Contents/MacOS/PathAtlas"
DEMO_SRC="${ROOT}/beta-demo/fixtures/DemoWorkspace"
DEMO_ROOT="/tmp/PathAtlasBetaDemo"
STORAGE="${ROOT}/beta-demo/storage"
LOG="${ROOT}/beta-demo/capture-log"
mkdir -p "$LOG"

if [[ ! -x "$EXEC" ]]; then
  echo "ERROR: Release app not found at ${APP}. Install or set PATHATLAS_APP." >&2
  exit 1
fi

mkdir -p "$OUT" "$LOG" "$(dirname "$STORAGE")"
/bin/bash "${ROOT}/beta-demo/generate-fixtures.sh"
rm -rf "$DEMO_ROOT" "$STORAGE"
ditto "$DEMO_SRC" "$DEMO_ROOT"

VERIFY="${ROOT}/scripts/verify-production-storage-unchanged.sh"
if [[ -x "$VERIFY" ]]; then
  /bin/bash "$VERIFY" before
fi

pkill -x PathAtlas 2>/dev/null || true
sleep 1

echo "==> Launching PathAtlas with demo storage"
PATHATLAS_STORAGE_ROOT="$STORAGE" "$EXEC" >"${LOG}/app-stdout.log" 2>&1 &
APP_PID=$!
sleep 4

add_demo_roots() {
  osascript <<APPLESCRIPT
tell application "PathAtlas" to activate
delay 1.5
tell application "System Events"
  tell process "PathAtlas"
    keystroke "o" using {command down, shift down}
  end tell
end tell
delay 1.2
tell application "System Events"
  keystroke "g" using {command down, shift down}
  delay 0.6
  keystroke "${DEMO_ROOT}/DemoProjects"
  keystroke return
  delay 0.8
  keystroke return
end tell
delay 2
tell application "System Events"
  tell process "PathAtlas"
    keystroke "o" using {command down, shift down}
  end tell
end tell
delay 1.2
tell application "System Events"
  keystroke "g" using {command down, shift down}
  delay 0.6
  keystroke "${DEMO_ROOT}/DemoDocuments"
  keystroke return
  delay 0.8
  keystroke return
end tell
delay 2
tell application "System Events"
  tell process "PathAtlas"
    keystroke "o" using {command down, shift down}
  end tell
end tell
delay 1.2
tell application "System Events"
  keystroke "g" using {command down, shift down}
  delay 0.6
  keystroke "${DEMO_ROOT}/DemoBackups"
  keystroke return
  delay 0.8
  keystroke return
end tell
APPLESCRIPT
}

capture_window() {
  local name="$1"
  local file="$2"
  sleep 2
  local wid
  wid="$(osascript -e 'tell application "System Events" to tell process "PathAtlas" to id of window 1' 2>/dev/null || true)"
  if [[ -n "$wid" ]]; then
    screencapture -x -l "$wid" "$file" 2>/dev/null || screencapture -x "$file"
  else
    screencapture -x "$file"
  fi
  echo "  captured ${name} -> ${file}"
}

click_sidebar() {
  local label="$1"
  osascript <<APPLESCRIPT
tell application "PathAtlas" to activate
delay 0.5
tell application "System Events"
  tell process "PathAtlas"
    try
      click (first button whose description contains "${label}") of window 1
    on error
      try
        click (first static text whose value is "${label}") of window 1
      end try
    end try
  end tell
end tell
APPLESCRIPT
  sleep 1.5
}

echo "==> Adding demo roots via Open panel (requires Accessibility for Terminal/Cursor)"
if ! add_demo_roots; then
  echo "WARN: Could not automate folder import — add ${DEMO_ROOT} manually." >&2
fi

echo "==> Waiting for indexing (45s)"
sleep 45

echo "==> Capturing screenshots"
capture_window "overview" "${OUT}/01-overview.png"
click_sidebar "Explorer"
capture_window "explorer" "${OUT}/02-explorer.png"
click_sidebar "File Types"
capture_window "file-types" "${OUT}/03-file-types.png"
click_sidebar "Intelligence"
capture_window "intelligence" "${OUT}/04-intelligence.png"
click_sidebar "Compare"
capture_window "compare" "${OUT}/06-compare.png"
click_sidebar "Timeline"
capture_window "timeline" "${OUT}/07-timeline.png"
click_sidebar "Reports"
capture_window "reports" "${OUT}/08-reports.png"

kill "$APP_PID" 2>/dev/null || pkill -x PathAtlas 2>/dev/null || true

if [[ -x "$VERIFY" ]]; then
  /bin/bash "$VERIFY" after
fi

echo "DONE: screenshots in ${OUT}"
