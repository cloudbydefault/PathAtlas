#!/usr/bin/env bash
# Builds PathAtlas, runs tests, then launches the DerivedData .app via macOS LaunchServices.
# The launched app is NOT tied to this shell (no SIGHUP on script exit).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DERIVED="${ROOT}/build/DerivedData"
LOG_DIR="${ROOT}/build/logs"
APP="${DERIVED}/Build/Products/Debug/PathAtlas.app"
EXEC="${APP}/Contents/MacOS/PathAtlas"
INFO_PLIST="${APP}/Contents/Info.plist"
BUILD_INFO="${ROOT}/PathAtlas/App/BuildInfo.generated.swift"
LAUNCH_LOG="${HOME}/Library/Application Support/PathAtlas/last-launch.log"

mkdir -p "$LOG_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
BUILD_LOG="${LOG_DIR}/build-${STAMP}.log"
TEST_LOG="${LOG_DIR}/test-${STAMP}.log"

read_build_info_field() {
  local key="$1"
  sed -n "s/.*${key} = \"\\([^\"]*\\)\".*/\\1/p" "$BUILD_INFO" 2>/dev/null | head -1
}

echo "==> PathAtlas run-latest (${STAMP})"
echo "    Logs: ${LOG_DIR}/"

echo "==> Generating build info"
/bin/bash "${ROOT}/scripts/generate-build-info.sh"

if [[ -x "${ROOT}/scripts/sync-app-icon.sh" ]]; then
  echo "==> Syncing AppIcon + BrandMark assets"
  /bin/bash "${ROOT}/scripts/sync-app-icon.sh"
fi

echo "==> Regenerating Xcode project"
xcodegen generate > "${LOG_DIR}/xcodegen-${STAMP}.log" 2>&1

echo "==> Building PathAtlas (Debug) — full log: ${BUILD_LOG}"
if ! xcodebuild \
  -scheme PathAtlas \
  -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  build >"$BUILD_LOG" 2>&1; then
  echo "ERROR: xcodebuild build failed (exit $?)" >&2
  echo "---- last 40 lines of ${BUILD_LOG} ----" >&2
  tail -40 "$BUILD_LOG" >&2
  exit 1
fi
if ! grep -Fq '** BUILD SUCCEEDED **' "$BUILD_LOG"; then
  echo "ERROR: Build log missing BUILD SUCCEEDED — see ${BUILD_LOG}" >&2
  tail -40 "$BUILD_LOG" >&2
  exit 1
fi
echo "    BUILD SUCCEEDED"

if [[ ! -d "$APP" ]] || [[ ! -x "$EXEC" ]]; then
  echo "ERROR: Expected app bundle or executable missing after build." >&2
  echo "       App: ${APP}" >&2
  echo "       Log: ${BUILD_LOG}" >&2
  exit 1
fi

RESOLVED_APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
RESOLVED_EXEC="$(cd "$(dirname "$EXEC")" && pwd)/$(basename "$EXEC")"
EXEC_MTIME="$(stat -f '%m' "$EXEC")"

MARKETING_VERSION="$(read_build_info_field marketingVersion)"
BUILD_NUMBER="$(read_build_info_field buildNumber)"
EXPECTED_BUILD_ID="$(read_build_info_field buildIdentifier)"

echo "==> Verifying app icon in bundle"
if ! /bin/bash "${ROOT}/scripts/verify-app-icon.sh" "$RESOLVED_APP" >"${LOG_DIR}/icon-verify-${STAMP}.log" 2>&1; then
  echo "ERROR: App icon verification failed — see ${LOG_DIR}/icon-verify-${STAMP}.log" >&2
  tail -20 "${LOG_DIR}/icon-verify-${STAMP}.log" >&2
  exit 1
fi

VERIFY_STORAGE="${ROOT}/scripts/verify-production-storage-unchanged.sh"
if [[ -x "$VERIFY_STORAGE" ]]; then
  echo "==> Production workspace checksum (before tests)"
  /bin/bash "$VERIFY_STORAGE" before
  PROD_CHECKSUM_BEFORE="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
fi

echo "==> Running unit tests — full log: ${TEST_LOG}"
echo "    Host: PathAtlas.app (TEST_HOST); main window suppressed; storage → PathAtlasTestStorage-<pid>"
echo "    UI tests (PathAtlasUITests) are not run — use xcodebuild test without -only-testing to include them."
if ! xcodebuild \
  -scheme PathAtlas \
  -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY=- \
  -parallel-testing-enabled NO \
  -only-testing:PathAtlasTests \
  test >"$TEST_LOG" 2>&1; then
  echo "ERROR: xcodebuild test failed (exit $?)" >&2
  echo "---- last 50 lines of ${TEST_LOG} ----" >&2
  tail -50 "$TEST_LOG" >&2
  exit 1
fi
if ! grep -Fq '** TEST SUCCEEDED **' "$TEST_LOG"; then
  echo "ERROR: Test log missing TEST SUCCEEDED — see ${TEST_LOG}" >&2
  tail -50 "$TEST_LOG" >&2
  exit 1
fi
echo "    TEST SUCCEEDED"

if [[ -x "$VERIFY_STORAGE" ]]; then
  echo "==> Production workspace checksum (after tests)"
  /bin/bash "$VERIFY_STORAGE" after
  PROD_CHECKSUM_AFTER="$(shasum -a 256 "${HOME}/Library/Application Support/PathAtlas/workspace.json" 2>/dev/null | awk '{print $1}' || echo missing)"
  if [[ "${PROD_CHECKSUM_BEFORE:-}" != "${PROD_CHECKSUM_AFTER:-}" ]]; then
    echo "WARN: production workspace.json checksum changed during tests — investigate test isolation." >&2
  else
    echo "    Production workspace.json unchanged by test run."
  fi
fi

# Do not launch if the product was not rebuilt/ present after tests.
if [[ ! -x "$EXEC" ]]; then
  echo "ERROR: Executable missing after tests — will not launch stale app." >&2
  exit 1
fi
if [[ "$(stat -f '%m' "$EXEC")" != "$EXEC_MTIME" ]]; then
  echo "    Note: executable timestamp changed during test (rebuilt)."
fi

echo "==> Stopping test host and any running PathAtlas instances"
pkill -x PathAtlas 2>/dev/null || true
sleep 1
rm -f "$LAUNCH_LOG" 2>/dev/null || true

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  echo "==> Registering bundle with Launch Services"
  "$LSREGISTER" -f -R -trusted "$RESOLVED_APP" >/dev/null 2>&1 || true
fi

echo "==> Launching: open -n \"${RESOLVED_APP}\""
open -n "$RESOLVED_APP"

verify_process_alive() {
  sleep "$1"
  pgrep -xq PathAtlas 2>/dev/null
}

APPEARED=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if pgrep -xq PathAtlas 2>/dev/null; then
    APPEARED=1
    break
  fi
  sleep 0.5
done

if [[ "$APPEARED" -ne 1 ]]; then
  echo "ERROR: PathAtlas did not start within 5s — see Console.app / ${LAUNCH_LOG}" >&2
  exit 1
fi

if ! verify_process_alive 5; then
  echo "ERROR: PathAtlas exited within 5s after launch." >&2
  exit 1
fi

PIDS="$(pgrep -x PathAtlas 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"

PLIST_VERSION=""
if [[ -f "$INFO_PLIST" ]]; then
  PLIST_VERSION="$(plutil -extract CFBundleShortVersionString raw "$INFO_PLIST" 2>/dev/null || true)"
fi

echo ""
echo "SUCCESS: PathAtlas is running (detached from this script)."
echo "  Version:     ${PLIST_VERSION:-${MARKETING_VERSION:-unknown}} (${BUILD_NUMBER:-?})"
echo "  Build ID:    ${EXPECTED_BUILD_ID:-unknown}"
echo "  App bundle:  ${RESOLVED_APP}"
echo "  Process(es): ${PIDS}"
echo "  Build log:   ${BUILD_LOG}"
echo "  Test log:    ${TEST_LOG}"

if [[ -f "$LAUNCH_LOG" ]]; then
  if [[ -n "$EXPECTED_BUILD_ID" ]] && grep -q "buildIdentifier=${EXPECTED_BUILD_ID}" "$LAUNCH_LOG"; then
    echo "  Launch log:  build identifier confirmed in ${LAUNCH_LOG}"
  else
    echo "  Launch log:  ${LAUNCH_LOG} (verify build id in About if needed)"
  fi
fi
