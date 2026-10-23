#!/usr/bin/env bash
# Capture real PathAtlas window screenshots for the public beta (isolated demo storage only).
#
# Outputs: screenshots/staging/*.png in this repo — review before git push.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGING="${ROOT}/screenshots/staging"
APP="${PATHATLAS_APP:-${HOME}/Applications/PathAtlas.app}"
EXEC="${APP}/Contents/MacOS/PathAtlas"
DEMO_SRC="${ROOT}/beta-demo/fixtures/DemoWorkspace"
DEMO_ROOT="/tmp/PathAtlasBetaDemo"
STORAGE="${ROOT}/beta-demo/storage"
LOG="${ROOT}/beta-demo/capture-log"
VALIDATOR="${ROOT}/beta-demo/validate-screenshot.sh"
AS_SCPT="${LOG}/demo-automation.scpt"
VERIFY="${ROOT}/scripts/verify-production-storage-unchanged.sh"

# shellcheck source=validate-screenshot.sh
source "$VALIDATOR"

APP_PID=""
PROD_BEFORE=""
DARK_MODE_INITIAL=""
CAPTURE_FAILED=0

mkdir -p "$LOG" "$STAGING"
rm -f "${STAGING}"/*.png 2>/dev/null || true

demo_as() {
  local step="$1"
  shift
  if ! osascript "$AS_SCPT" "$@" 2>"${LOG}/osascript-${step}.err"; then
    echo "ERROR: AppleScript step '${step}' failed (command: $*)." >&2
    if [[ -s "${LOG}/osascript-${step}.err" ]]; then
      cat "${LOG}/osascript-${step}.err" >&2
    fi
    return 1
  fi
  return 0
}

demo_query() {
  local step="$1"
  shift
  local out
  if ! out="$(osascript "$AS_SCPT" "$@" 2>"${LOG}/osascript-${step}.err")"; then
    echo "ERROR: AppleScript query '${step}' failed (command: $*)." >&2
    if [[ -s "${LOG}/osascript-${step}.err" ]]; then
      cat "${LOG}/osascript-${step}.err" >&2
    fi
    return 1
  fi
  printf '%s' "$out"
}

read_dark_mode() {
  DARK_MODE_INITIAL="$(osascript -e 'tell application "System Events" to tell appearance preferences to return dark mode' 2>/dev/null || echo "")"
}

restore_appearance() {
  if [[ "$DARK_MODE_INITIAL" == "true" || "$DARK_MODE_INITIAL" == "false" ]]; then
    osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to ${DARK_MODE_INITIAL}" >/dev/null 2>&1 || true
  fi
}

verify_production_after() {
  if [[ -x "$VERIFY" ]]; then
    /bin/bash "$VERIFY" after || true
    local prod_after
    prod_after="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
    if [[ -n "$PROD_BEFORE" && "$PROD_BEFORE" != "$prod_after" ]]; then
      echo "ERROR: Production workspace.json checksum changed during capture." >&2
      CAPTURE_FAILED=1
    fi
  fi
}

cleanup_demo() {
  if [[ -n "$APP_PID" ]] && kill -0 "$APP_PID" 2>/dev/null; then
    kill "$APP_PID" 2>/dev/null || true
    wait "$APP_PID" 2>/dev/null || true
  fi
  pkill -x PathAtlas 2>/dev/null || true
}

on_exit() {
  local ec=$?
  cleanup_demo
  restore_appearance
  verify_production_after
  if [[ "$CAPTURE_FAILED" -eq 1 ]]; then
    ec=1
  fi
  exit "$ec"
}

trap on_exit EXIT

echo "==> Preflight: bash + AppleScript compilation"
bash -n "${ROOT}/beta-demo/capture-screenshots.sh"
/bin/bash "${ROOT}/beta-demo/compile-applescript.sh" >/dev/null

if [[ ! -x "$EXEC" ]]; then
  echo "ERROR: Release app not found at ${APP}. Set PATHATLAS_APP or install to ~/Applications." >&2
  CAPTURE_FAILED=1
  exit 1
fi

if ! osascript -e 'tell application "System Events" to return name of processes' >/dev/null 2>&1; then
  echo "ERROR: Accessibility permission required (System Settings → Privacy & Security → Accessibility)." >&2
  CAPTURE_FAILED=1
  exit 1
fi

read_dark_mode

if [[ -x "$VERIFY" ]]; then
  /bin/bash "$VERIFY" before
  PROD_BEFORE="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
fi

/bin/bash "${ROOT}/beta-demo/generate-fixtures.sh"
rm -rf "$DEMO_ROOT" "$STORAGE"
ditto "$DEMO_SRC" "$DEMO_ROOT"

echo "==> Stopping all PathAtlas processes (demo uses isolated storage only)"
if pgrep -xq PathAtlas 2>/dev/null; then
  pkill -x PathAtlas 2>/dev/null || true
  sleep 2
fi
if pgrep -xq PathAtlas 2>/dev/null; then
  echo "ERROR: PathAtlas is still running. Quit manually, then re-run." >&2
  CAPTURE_FAILED=1
  exit 1
fi

echo "==> Enabling dark mode for consistent captures"
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'

echo "==> Launching demo PathAtlas"
PATHATLAS_STORAGE_ROOT="$STORAGE" "$EXEC" >>"${LOG}/app-stdout.log" 2>&1 &
APP_PID=$!
sleep 2

if ! kill -0 "$APP_PID" 2>/dev/null; then
  echo "ERROR: Demo PathAtlas failed to start. See ${LOG}/app-stdout.log" >&2
  CAPTURE_FAILED=1
  exit 1
fi

if [[ "$(pgrep -x PathAtlas 2>/dev/null | wc -l | tr -d ' ')" != "1" ]]; then
  echo "ERROR: Expected exactly one PathAtlas process." >&2
  CAPTURE_FAILED=1
  exit 1
fi

echo "    Demo PID: ${APP_PID}  storage: ${STORAGE}"

wait_for_indexing() {
  local min_indices="${1:-3}"
  local timeout="${2:-180}"
  local elapsed=0
  echo "==> Waiting for demo indexing (up to ${timeout}s)"
  while [[ "$elapsed" -lt "$timeout" ]]; do
    local sqlite_count ui_text
    sqlite_count="$(find "$STORAGE/indices" -name '*.sqlite' 2>/dev/null | wc -l | tr -d ' ')"
    ui_text="$(demo_query wait-index ui-text "$APP_PID" 2>/dev/null || echo "")"
    if [[ "${sqlite_count:-0}" -ge "$min_indices" ]] \
      && [[ "$ui_text" != *"Scanning"* ]] \
      && [[ "$ui_text" != *"Building file index"* ]]; then
      echo "    indices: ${sqlite_count}"
      return 0
    fi
    sleep 3
    elapsed=$((elapsed + 3))
  done
  echo "ERROR: Indexing did not settle in time." >&2
  return 1
}

capture_demo_window() {
  local label="$1"
  local outfile="$2"
  demo_as resize "resize-window" "$APP_PID" || return 1
  local wid
  wid="$(demo_query window-id-get window-id "$APP_PID" 2>/dev/null || true)"
  if [[ -z "$wid" ]]; then
    echo "ERROR: No window ID for demo PathAtlas (${label}). Grant Screen Recording to Terminal." >&2
    return 1
  fi
  if ! screencapture -x -l "$wid" "$outfile"; then
    echo "ERROR: Window screencapture failed for ${label} (window id ${wid})." >&2
    rm -f "$outfile"
    return 1
  fi
  validate_screenshot "$outfile" "$label"
}

echo "==> Importing demo folders"
demo_as import-demo-workspace import-folder "$APP_PID" "${DEMO_ROOT}/DemoWorkspace"
demo_as import-compare-left import-folder "$APP_PID" "${DEMO_ROOT}/CompareLeft"
demo_as import-compare-right import-folder "$APP_PID" "${DEMO_ROOT}/CompareRight"

echo "==> Verifying demo workspace on disk"
/bin/bash "${ROOT}/beta-demo/verify-demo-workspace.sh" "$STORAGE" 3

wait_for_indexing 3 180

echo "==> Verifying Explorer shows fictional demo folders (UI)"
demo_as nav-explorer click-sidebar "$APP_PID" "Explorer"
demo_as select-demo-root click-static-text "$APP_PID" "DemoWorkspace"
ui_after="$(demo_query ui-check-explorer ui-text "$APP_PID")"
for token in DemoProjects AtlasWebsite DemoDocuments; do
  if [[ "$ui_after" != *"$token"* ]]; then
    echo "ERROR: Explorer UI missing expected demo label '${token}'." >&2
    CAPTURE_FAILED=1
    exit 1
  fi
done

echo "==> Capturing → ${STAGING}/ (staging — not published until you approve)"
demo_as nav-overview click-sidebar "$APP_PID" "Overview"
capture_demo_window "overview" "${STAGING}/01-overview.png"

demo_as nav-explorer-cap click-sidebar "$APP_PID" "Explorer"
demo_as select-root-again click-static-text "$APP_PID" "DemoWorkspace"
capture_demo_window "explorer" "${STAGING}/02-explorer.png"

demo_as nav-filetypes click-sidebar "$APP_PID" "File Types"
capture_demo_window "file-types" "${STAGING}/03-file-types.png"

demo_as nav-intel click-sidebar "$APP_PID" "Explorer"
demo_as intel-demo click-static-text "$APP_PID" "DemoProjects"
demo_as intel-atlas click-static-text "$APP_PID" "AtlasWebsite"
demo_as nav-intelligence click-sidebar "$APP_PID" "Intelligence"
demo_as reanalyze reanalyze "$APP_PID"
sleep 2
ui_intel="$(demo_query ui-intel ui-text "$APP_PID")"
if [[ "$ui_intel" != *"Quick"* && "$ui_intel" != *"Intelligence"* && "$ui_intel" != *"category"* ]]; then
  echo "WARN: Intelligence view may not show analysis yet; check staging/04-intelligence.png manually." >&2
fi
capture_demo_window "intelligence" "${STAGING}/04-intelligence.png"

has_explain="$(demo_query explain-exists explain-exists "$APP_PID" 2>/dev/null || echo "false")"
if [[ "$has_explain" == "true" ]]; then
  enabled="$(demo_query explain-enabled explain-enabled "$APP_PID" 2>/dev/null || echo "false")"
  if [[ "$enabled" == "true" ]]; then
    demo_as explain-click click-button "$APP_PID" "Explain with AI"
    echo "==> Waiting for on-device AI (up to 90s)"
    wait=0
    while [[ "$wait" -lt 90 ]]; do
      ui_ai="$(demo_query ui-ai ui-text "$APP_PID")"
      if [[ "$ui_ai" == *"Summary"* || "$ui_ai" == *"Evidence"* ]]; then
        capture_demo_window "apple-ai" "${STAGING}/05-apple-ai.png"
        break
      fi
      sleep 3
      wait=$((wait + 3))
    done
  else
    echo "==> Skipping 05-apple-ai.png (Explain with AI disabled)"
  fi
else
  echo "==> Skipping 05-apple-ai.png (Explain with AI not available)"
fi

demo_as nav-compare click-sidebar "$APP_PID" "Compare"
demo_as compare-a select-popup "$APP_PID" 1 "CompareLeft"
demo_as compare-b select-popup "$APP_PID" 2 "CompareRight"
demo_as compare-run click-button "$APP_PID" "Compare"
wait=0
ui_cmp=""
while [[ "$wait" -lt 60 ]]; do
  ui_cmp="$(demo_query ui-compare ui-text "$APP_PID")"
  if [[ "$ui_cmp" == *"Only A"* || "$ui_cmp" == *"Only B"* || "$ui_cmp" == *"Changed"* ]]; then
    break
  fi
  sleep 2
  wait=$((wait + 2))
done
if [[ "$ui_cmp" != *"Only A"* && "$ui_cmp" != *"Only B"* && "$ui_cmp" != *"Changed"* ]]; then
  echo "ERROR: Compare view did not show diff filters after run." >&2
  CAPTURE_FAILED=1
  exit 1
fi
capture_demo_window "compare" "${STAGING}/06-compare.png"

demo_as nav-timeline click-sidebar "$APP_PID" "Timeline"
demo_as timeline-root select-popup "$APP_PID" 1 "DemoWorkspace"
demo_as snap1 click-button "$APP_PID" "Save Snapshot"
sleep 3
echo "demo-timeline-marker" >> "${DEMO_ROOT}/DemoProjects/AtlasWebsite/README.md"
demo_as nav-explorer-rescan click-sidebar "$APP_PID" "Explorer"
demo_as pick-root-rescan click-static-text "$APP_PID" "DemoWorkspace"
demo_as rescan menu-rescan "$APP_PID"
wait_for_indexing 3 120
demo_as nav-timeline2 click-sidebar "$APP_PID" "Timeline"
demo_as timeline-root2 select-popup "$APP_PID" 1 "DemoWorkspace"
demo_as snap2 click-button "$APP_PID" "Save Snapshot"
sleep 3
/bin/bash "${ROOT}/beta-demo/verify-demo-workspace.sh" "$STORAGE" 3
ui_tl="$(demo_query ui-timeline ui-text "$APP_PID")"
if [[ "$ui_tl" != *"Snapshot"* && "$ui_tl" != *"snap"* && "$ui_tl" != *"Scan history"* ]]; then
  echo "WARN: Timeline may not list snapshots yet; review 07-timeline.png manually." >&2
fi
demo_as timeline-compare click-button "$APP_PID" "Compare Snapshots" || true
capture_demo_window "timeline" "${STAGING}/07-timeline.png"

demo_as nav-reports click-sidebar "$APP_PID" "Reports"
demo_as reports-root click-static-text "$APP_PID" "DemoWorkspace"
sleep 2
ui_rep="$(demo_query ui-reports ui-text "$APP_PID")"
if [[ "$ui_rep" != *"Preview"* ]]; then
  echo "ERROR: Reports view missing Preview section." >&2
  CAPTURE_FAILED=1
  exit 1
fi
capture_demo_window "reports" "${STAGING}/08-reports.png"

APP_PID=""
cleanup_demo
trap - EXIT
restore_appearance
verify_production_after

if [[ "$CAPTURE_FAILED" -eq 1 ]]; then
  exit 1
fi

echo ""
echo "SUCCESS: Staged captures in ${STAGING}/"
echo "Review every PNG, then run:  cd \"${ROOT}\" && ./beta-demo/approve-screenshots.sh"
