#!/usr/bin/env bash
# Shared paths and version helpers for PathAtlas release scripts.
set -euo pipefail

release_root() {
  cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd
}

ROOT="$(release_root)"
export ROOT

read_project_yaml_field() {
  local key="$1"
  awk -F': ' -v k="$key" '$1 ~ k { gsub(/"/, "", $2); print $2; exit }' "${ROOT}/project.yml"
}

export MARKETING_VERSION="${PATHATLAS_MARKETING_VERSION:-$(read_project_yaml_field MARKETING_VERSION)}"
export BUILD_NUMBER="${PATHATLAS_BUILD_NUMBER:-$(read_project_yaml_field CURRENT_PROJECT_VERSION)}"
export RELEASE_LABEL="${PATHATLAS_RELEASE_LABEL:-rc1}"
if [[ -n "${PATHATLAS_DMG_NAME:-}" ]]; then
  export DMG_NAME="${PATHATLAS_DMG_NAME}"
else
  export DMG_NAME="PathAtlas-${MARKETING_VERSION}-${RELEASE_LABEL}.dmg"
fi

export DERIVED_RELEASE="${ROOT}/build/DerivedData-Release"
export BUILD_LOG_DIR="${ROOT}/build/logs"
export DIST_DIR="${ROOT}/dist"
export APP_RELEASE="${DERIVED_RELEASE}/Build/Products/Release/PathAtlas.app"
export EXEC_RELEASE="${APP_RELEASE}/Contents/MacOS/PathAtlas"
export INSTALL_PATH="${HOME}/Applications/PathAtlas.app"

# Apple Development team (local release candidate signing).
export DEVELOPMENT_TEAM="${PATHATLAS_DEVELOPMENT_TEAM:-6Y25FV6D3R}"
