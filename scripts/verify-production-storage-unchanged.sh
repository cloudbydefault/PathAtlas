#!/usr/bin/env bash
# Records checksums of production PathAtlas metadata (not SQLite bodies) for before/after test comparison.
set -euo pipefail

PROD_DIR="${HOME}/Library/Application Support/PathAtlas"
WS="${PROD_DIR}/workspace.json"
INDICES="${PROD_DIR}/indices"
STAMP="${1:-snapshot}"

checksum_file() {
  local f="$1"
  if [[ -f "$f" ]]; then
    shasum -a 256 "$f" | awk '{print $1}'
  else
    echo "(missing)"
  fi
}

echo "==> Production storage checksum [$STAMP]"
echo "    workspace.json: $(checksum_file "$WS")"
if [[ -d "$INDICES" ]]; then
  echo "    indices/*.sqlite count: $(find "$INDICES" -maxdepth 1 -name '*.sqlite' 2>/dev/null | wc -l | tr -d ' ')"
  find "$INDICES" -maxdepth 1 -name '*.sqlite' 2>/dev/null | sort | while read -r db; do
    echo "      $(basename "$db"): $(shasum -a 256 "$db" | awk '{print $1}')"
  done
else
  echo "    indices: (missing dir)"
fi
