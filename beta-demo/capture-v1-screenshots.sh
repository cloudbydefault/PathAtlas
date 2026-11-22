#!/usr/bin/env bash
# Capture V1 primary navigation screenshots (isolated demo storage only).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGING="${ROOT}/screenshots/staging"
FINAL="${ROOT}/screenshots"
APP="${PATHATLAS_APP:-${HOME}/Applications/PathAtlas.app}"
EXEC="${APP}/Contents/MacOS/PathAtlas"
DEMO_SRC="${ROOT}/beta-demo/fixtures/DemoWorkspace"
DEMO_ROOT="/tmp/PathAtlasBetaDemo"
STORAGE="${ROOT}/beta-demo/storage"
LOG="${ROOT}/beta-demo/capture-log"
AS_SCPT="${LOG}/demo-automation.scpt"
VALIDATOR="${ROOT}/beta-demo/validate-screenshot.sh"
VERIFY="${ROOT}/scripts/verify-production-storage-unchanged.sh"

# shellcheck source=validate-screenshot.sh
source "$VALIDATOR"

APP_PID=""
PROD_BEFORE=""
CAPTURE_FAILED=0

mkdir -p "$LOG" "$STAGING" "$FINAL"
rm -f "${STAGING}"/0*-v1-*.png 2>/dev/null || true

demo_as() {
  local step="$1"
  shift
  if ! osascript "$AS_SCPT" "$@" 2>"${LOG}/osascript-${step}.err"; then
    echo "ERROR: AppleScript step '${step}' failed." >&2
    [[ -s "${LOG}/osascript-${step}.err" ]] && cat "${LOG}/osascript-${step}.err" >&2
    return 1
  fi
}

demo_query() {
  osascript "$AS_SCPT" "$@" 2>"${LOG}/osascript-query.err"
}

capture_window() {
  local label="$1" outfile="$2"
  demo_as resize "resize-window" "$APP_PID" || return 1
  local wid
  wid="$(demo_query window-id "$APP_PID" 2>/dev/null || true)"
  [[ -n "$wid" ]] || { echo "ERROR: No window for ${label}" >&2; return 1; }
  screencapture -x -l "$wid" "$outfile" || return 1
  validate_screenshot "$outfile" "$label"
}

cleanup_demo() {
  [[ -n "$APP_PID" ]] && kill "$APP_PID" 2>/dev/null || true
  pkill -x PathAtlas 2>/dev/null || true
}

on_exit() {
  cleanup_demo
  if [[ -x "$VERIFY" && -n "$PROD_BEFORE" ]]; then
    local prod_after
    prod_after="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
  [[ "$PROD_BEFORE" != "$prod_after" ]] && echo "ERROR: Production workspace.json changed during capture." >&2 && CAPTURE_FAILED=1
  fi
  exit "$CAPTURE_FAILED"
}
trap on_exit EXIT

[[ -x "$EXEC" ]] || { echo "ERROR: Install Release app first: ${APP}" >&2; exit 1; }
/bin/bash "${ROOT}/beta-demo/compile-applescript.sh" >/dev/null

if [[ -x "$VERIFY" ]]; then
  PROD_BEFORE="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
fi

/bin/bash "${ROOT}/beta-demo/generate-fixtures.sh"
rm -rf "$DEMO_ROOT" "$STORAGE"
ditto "$DEMO_SRC" "$DEMO_ROOT"
pkill -x PathAtlas 2>/dev/null || true
sleep 1

PATHATLAS_STORAGE_ROOT="$STORAGE" "$EXEC" >>"${LOG}/app-v1.log" 2>&1 &
APP_PID=$!
sleep 3
kill -0 "$APP_PID" 2>/dev/null || { echo "ERROR: Demo app failed to start" >&2; exit 1; }

demo_as import import-folder "$APP_PID" "${DEMO_ROOT}/DemoWorkspace"
sleep 5

declare -a NAV=(
  "Home:01-v1-home"
  "Backup & Sync:02-v1-backup"
  "Explorer:03-v1-explorer"
  "Storage:04-v1-storage"
  "History:05-v1-history"
)

for entry in "${NAV[@]}"; do
  section="${entry%%:*}"
  file="${entry##*:}"
  demo_as "nav-${file}" click-sidebar "$APP_PID" "$section"
  sleep 1
  capture_window "$file" "${STAGING}/${file}.png" || CAPTURE_FAILED=1
done

if [[ "$CAPTURE_FAILED" -eq 0 ]]; then
  cp -f "${STAGING}"/0*-v1-*.png "$FINAL/"
  echo "SUCCESS: V1 screenshots in ${FINAL}/"
  APP_PID=""
  trap - EXIT
  cleanup_demo
  exit 0
fi
exit 1