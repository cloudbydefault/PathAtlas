#!/usr/bin/env bash
# Build PathAtlas (Debug) and launch the DerivedData .app — no unit tests.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DERIVED="${ROOT}/build/DerivedData"
LOG_DIR="${ROOT}/build/logs"
APP="${DERIVED}/Build/Products/Debug/PathAtlas.app"
EXEC="${APP}/Contents/MacOS/PathAtlas"
INFO_PLIST="${APP}/Contents/Info.plist"
BUILD_INFO="${ROOT}/PathAtlas/App/BuildInfo.generated.swift"

mkdir -p "$LOG_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
BUILD_LOG="${LOG_DIR}/build-${STAMP}.log"

read_build_info_field() {
  local key="$1"
  sed -n "s/.*${key} = \"\\([^\"]*\\)\".*/\\1/p" "$BUILD_INFO" 2>/dev/null | head -1
}

echo "==> PathAtlas run-app (${STAMP})"
echo "    Logs: ${LOG_DIR}/"

echo "==> Generating build info"
/bin/bash "${ROOT}/scripts/generate-build-info.sh"

if [[ -x "${ROOT}/scripts/sync-app-icon.sh" ]]; then
  echo "==> Syncing AppIcon + BrandMark assets"
  /bin/bash "${ROOT}/scripts/sync-app-icon.sh"
fi

echo "==> Regenerating Xcode project"
xcodegen generate > "${LOG_DIR}/xcodegen-${STAMP}.log" 2>&1

echo "==> Building PathAtlas (Debug, unsigned) — full log: ${BUILD_LOG}"
if ! xcodebuild \
  -scheme PathAtlas \
  -project PathAtlas.xcodeproj \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY=- \
  build >"$BUILD_LOG" 2>&1; then
  echo "ERROR: xcodebuild build failed — full log: ${BUILD_LOG}" >&2
  echo "---- xcodebuild errors (grep) ----" >&2
  grep -E -n 'error:|signing certificate|BUILD FAILED' "$BUILD_LOG" >&2 || true
  echo "---- last 40 lines ----" >&2
  tail -40 "$BUILD_LOG" >&2
  exit 1
fi
if ! grep -Fq '** BUILD SUCCEEDED **' "$BUILD_LOG"; then
  echo "ERROR: Build log missing BUILD SUCCEEDED — will not launch. Log: ${BUILD_LOG}" >&2
  grep -E -n 'error:|BUILD FAILED' "$BUILD_LOG" >&2 || true
  tail -40 "$BUILD_LOG" >&2
  exit 1
fi
echo "    BUILD SUCCEEDED"

if [[ ! -d "$APP" ]] || [[ ! -x "$EXEC" ]]; then
  echo "ERROR: App bundle or executable missing after build — will not launch." >&2
  exit 1
fi

RESOLVED_APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"

if [[ -d "/Applications/PathAtlas.app" ]]; then
  INSTALLED_VER="$(plutil -extract CFBundleShortVersionString raw "/Applications/PathAtlas.app/Contents/Info.plist" 2>/dev/null || echo unknown)"
  echo "==> NOTE: /Applications/PathAtlas.app exists (version ${INSTALLED_VER})."
  echo "    Launch Services may prefer it for com.pathatlas.app; test this build path in Finder:"
  echo "    ${RESOLVED_APP}"
fi

echo "==> Verifying app icon in bundle"
if ! /bin/bash "${ROOT}/scripts/verify-app-icon.sh" "$RESOLVED_APP" >"${LOG_DIR}/icon-verify-${STAMP}.log" 2>&1; then
  echo "ERROR: App icon verification failed — see ${LOG_DIR}/icon-verify-${STAMP}.log" >&2
  tail -20 "${LOG_DIR}/icon-verify-${STAMP}.log" >&2
  exit 1
fi

echo "==> Stopping previously running PathAtlas instances"
pkill -x PathAtlas 2>/dev/null || true
sleep 1

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  echo "==> Registering bundle with Launch Services"
  "$LSREGISTER" -f -R -trusted "$RESOLVED_APP" >/dev/null 2>&1 || true
fi

echo "==> Launching: open -n \"${RESOLVED_APP}\""
open -n "$RESOLVED_APP"

APPEARED=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if pgrep -xq PathAtlas 2>/dev/null; then
    APPEARED=1
    break
  fi
  sleep 0.5
done

if [[ "$APPEARED" -ne 1 ]]; then
  echo "ERROR: PathAtlas did not start within 5s." >&2
  exit 1
fi

sleep 5
if ! pgrep -xq PathAtlas 2>/dev/null; then
  echo "ERROR: PathAtlas exited within 5s after launch." >&2
  exit 1
fi

PIDS="$(pgrep -x PathAtlas 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"
MARKETING_VERSION="$(read_build_info_field marketingVersion)"
BUILD_NUMBER="$(read_build_info_field buildNumber)"
PLIST_VERSION=""
if [[ -f "$INFO_PLIST" ]]; then
  PLIST_VERSION="$(plutil -extract CFBundleShortVersionString raw "$INFO_PLIST" 2>/dev/null || true)"
fi

echo ""
echo "SUCCESS: PathAtlas is running."
echo "  Version:     ${PLIST_VERSION:-${MARKETING_VERSION:-unknown}} (${BUILD_NUMBER:-?})"
echo "  App bundle:  ${RESOLVED_APP}"
echo "  Process(es): ${PIDS}"
echo "  Build log:   ${BUILD_LOG}"
