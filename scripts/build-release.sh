#!/usr/bin/env bash
# Release build: sync icons, compile PathAtlas (Release), verify icon + codesign.
set -euo pipefail

source "$(dirname "$0")/release-common.sh"

STAMP="$(date +%Y%m%d-%H%M%S)"
BUILD_LOG="${BUILD_LOG_DIR}/release-build-${STAMP}.log"
ICON_LOG="${BUILD_LOG_DIR}/release-icon-${STAMP}.log"
SIGN_LOG="${BUILD_LOG_DIR}/release-sign-${STAMP}.log"

mkdir -p "$BUILD_LOG_DIR" "$DIST_DIR"

echo "==> PathAtlas Release build (${MARKETING_VERSION} ${RELEASE_LABEL})"
echo "    DerivedData: ${DERIVED_RELEASE}"
echo "    Log: ${BUILD_LOG}"

echo "==> Generating build info"
/bin/bash "${ROOT}/scripts/generate-build-info.sh"

echo "==> Syncing AppIcon from AppIcon-1024.png"
/bin/bash "${ROOT}/scripts/sync-app-icon.sh"

echo "==> Regenerating Xcode project"
xcodegen generate > "${BUILD_LOG_DIR}/xcodegen-release-${STAMP}.log" 2>&1

echo "==> xcodebuild (Release, arm64 + x86_64 when supported)"
# Build without Xcode automatic signing (avoids "Mac Development" cert mismatch); sign once after icons are final.
if ! xcodebuild \
  -scheme PathAtlas \
  -project PathAtlas.xcodeproj \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED_RELEASE" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build >"$BUILD_LOG" 2>&1; then
  echo "ERROR: Release build failed — see ${BUILD_LOG}" >&2
  tail -50 "$BUILD_LOG" >&2
  exit 1
fi

if ! grep -Fq '** BUILD SUCCEEDED **' "$BUILD_LOG"; then
  echo "ERROR: Build log missing BUILD SUCCEEDED" >&2
  tail -40 "$BUILD_LOG" >&2
  exit 1
fi

if [[ ! -x "$EXEC_RELEASE" ]]; then
  echo "ERROR: Release executable missing at ${EXEC_RELEASE}" >&2
  exit 1
fi

echo "==> Architecture"
/usr/bin/lipo -info "$EXEC_RELEASE" || file "$EXEC_RELEASE"

echo "==> Rebuilding AppIcon.icns (must finish before code signing)"
/bin/bash "${ROOT}/scripts/compile-app-icon-icns.sh" "${APP_RELEASE}/Contents/Resources/AppIcon.icns"

echo "==> App icon verification"
if ! /bin/bash "${ROOT}/scripts/verify-app-icon.sh" "$APP_RELEASE" >"$ICON_LOG" 2>&1; then
  echo "ERROR: Icon verification failed — ${ICON_LOG}" >&2
  tail -25 "$ICON_LOG" >&2
  exit 1
fi
cat "$ICON_LOG"

echo "==> Icon diagnostics"
/bin/bash "${ROOT}/scripts/diagnose-app-icon.sh" "$APP_RELEASE" || true

echo "==> Code signing (Apple Development, hardened runtime)"
SIGN_MODE="apple-development"
SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ { print $2; exit }')"
if [[ -z "$SIGN_IDENTITY" ]]; then
  if [[ "${PATHATLAS_ADHOC_RELEASE:-0}" == "1" ]]; then
    SIGN_MODE="ad-hoc"
    SIGN_IDENTITY="-"
    echo "WARN: No Apple Development identity — signing ad-hoc for personal local use (not notarized)."
  else
    echo "ERROR: No Apple Development signing identity found in Keychain." >&2
    echo "       Set PATHATLAS_ADHOC_RELEASE=1 for ad-hoc personal builds, or install an Apple Development certificate." >&2
    security find-identity -v -p codesigning 2>/dev/null || true
    exit 1
  fi
else
  echo "    Identity: ${SIGN_IDENTITY}"
fi
if [[ "$SIGN_MODE" == "ad-hoc" ]]; then
  codesign --force --deep --options runtime --timestamp=none \
    --entitlements "${ROOT}/PathAtlas/PathAtlas.entitlements" \
    --sign "-" \
    "$APP_RELEASE" >>"$SIGN_LOG" 2>&1
else
  codesign --force --deep --options runtime --timestamp=none \
    --entitlements "${ROOT}/PathAtlas/PathAtlas.entitlements" \
    --sign "$SIGN_IDENTITY" \
    "$APP_RELEASE" >>"$SIGN_LOG" 2>&1
fi
export PATHATLAS_SIGN_MODE="$SIGN_MODE"

echo "==> Code signature verification"
if ! codesign --verify --deep --strict --verbose=2 "$APP_RELEASE" >>"$SIGN_LOG" 2>&1; then
  echo "ERROR: codesign verify failed — ${SIGN_LOG}" >&2
  cat "$SIGN_LOG" >&2
  exit 1
fi
grep -E 'Authority=|TeamIdentifier=|flags=' "$SIGN_LOG" || cat "$SIGN_LOG"

echo ""
echo "SUCCESS: Release build ready"
echo "  Version:     ${MARKETING_VERSION} (${BUILD_NUMBER}) ${RELEASE_LABEL}"
echo "  Sign mode:   ${SIGN_MODE:-apple-development}"
echo "  App bundle:  ${APP_RELEASE}"
echo "  Build log:   ${BUILD_LOG}"
echo "  Sign log:    ${SIGN_LOG}"
