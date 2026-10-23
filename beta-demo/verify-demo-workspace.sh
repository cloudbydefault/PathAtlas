#!/usr/bin/env bash
# Verify isolated demo storage contains expected roots and indices after import.
set -euo pipefail

STORAGE="${1:?demo storage path}"
MIN_ROOTS="${2:-3}"

WORKSPACE="${STORAGE}/workspace.json"
if [[ ! -f "$WORKSPACE" ]]; then
  echo "ERROR: Demo workspace.json missing at ${WORKSPACE}" >&2
  exit 1
fi

ROOT_NAMES="$(python3 - <<PY
import json, sys
with open("${WORKSPACE}") as f:
    data = json.load(f)
roots = data.get("roots") or []
names = sorted({r.get("displayName", "") for r in roots})
print(len(roots))
print("|".join(names))
PY
)"

ROOT_COUNT="${ROOT_NAMES%%|*}"
NAME_LIST="${ROOT_NAMES#*|}"

if [[ "$ROOT_COUNT" -lt "$MIN_ROOTS" ]]; then
  echo "ERROR: Expected at least ${MIN_ROOTS} demo roots, found ${ROOT_COUNT} in ${WORKSPACE}" >&2
  echo "  Roots: ${NAME_LIST}" >&2
  exit 1
fi

for expected in DemoWorkspace CompareLeft CompareRight; do
  if [[ "$NAME_LIST" != *"$expected"* ]]; then
    echo "ERROR: Demo root missing: ${expected}" >&2
    echo "  Found: ${NAME_LIST}" >&2
    exit 1
  fi
done

SQLITE_COUNT="$(find "${STORAGE}/indices" -name '*.sqlite' 2>/dev/null | wc -l | tr -d ' ')"
if [[ "${SQLITE_COUNT:-0}" -lt "$MIN_ROOTS" ]]; then
  echo "ERROR: Expected at least ${MIN_ROOTS} index databases, found ${SQLITE_COUNT:-0}" >&2
  exit 1
fi

echo "OK: demo workspace ${ROOT_COUNT} roots, ${SQLITE_COUNT} indices (${NAME_LIST})"
