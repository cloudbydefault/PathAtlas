#!/usr/bin/env bash
# Install signed Release build to ~/Applications/PathAtlas.app (preserves Application Support).
set -euo pipefail

source "$(dirname "$0")/release-common.sh"

if [[ ! -d "$APP_RELEASE" ]] || [[ ! -x "$EXEC_RELEASE" ]]; then
  echo "ERROR: Release app not found. Run ./scripts/build-release.sh first." >&2
  exit 1
fi

echo "==> Verifying release signature before install"
if ! codesign --verify --deep --strict --verbose=2 "$APP_RELEASE" >/dev/null 2>&1; then
  echo "ERROR: Release app failed codesign verification — refusing to install." >&2
  exit 1
fi

echo "==> Quitting running PathAtlas instances"
pkill -x PathAtlas 2>/dev/null || true
sleep 1

INSTALL_STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP=""
if [[ -d "$INSTALL_PATH" ]]; then
  BACKUP="${HOME}/Applications/PathAtlas.app.backup-${INSTALL_STAMP}"
  echo "==> Backing up existing install to ${BACKUP}"
  ditto "$INSTALL_PATH" "$BACKUP"
fi

echo "==> Installing to ${INSTALL_PATH}"
mkdir -p "${HOME}/Applications"
ditto "$APP_RELEASE" "$INSTALL_PATH"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  echo "==> Registering with Launch Services"
  "$LSREGISTER" -f -R -trusted "$INSTALL_PATH" >/dev/null 2>&1 || true
fi

echo "==> Post-install signature"
codesign --verify --deep --strict --verbose=2 "$INSTALL_PATH" 2>&1 | grep -E 'Authority=|TeamIdentifier=' || true

echo "==> Launching installed app"
open -a "$INSTALL_PATH"

sleep 3
if pgrep -xq PathAtlas; then
  echo ""
  echo "SUCCESS: PathAtlas is running from ${INSTALL_PATH}"
  if [[ -n "$BACKUP" ]]; then
    echo "  Backup:   ${BACKUP}"
    echo "  Rollback: rm -rf '${INSTALL_PATH}' && ditto '${BACKUP}' '${INSTALL_PATH}'"
  fi
else
  echo "WARN: PathAtlas did not appear in process list — open manually from Applications." >&2
fi

echo ""
echo "NOTE: Application Support was not modified:"
echo "  ~/Library/Application Support/PathAtlas/"
