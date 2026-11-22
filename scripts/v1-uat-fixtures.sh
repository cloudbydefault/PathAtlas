#!/usr/bin/env bash
# PathAtlas manual UAT fixtures; never writes to an external archive.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$ROOT/build/v1-uat"
SOURCE="$BASE/Source"
EXPECTED1="$BASE/Expected-v1"
EXPECTED2="$BASE/Expected-v2"
action=""
if [[ "$#" -gt 0 ]]; then action="$1"; fi
if [[ -L "$ROOT/build" || -L "$BASE" || -L "$SOURCE" ]]; then
  echo "ERROR: unsafe symlink in fixture path"; exit 2
fi
case "$action" in
prepare)
  if [[ -e "$SOURCE" || -e "$EXPECTED1" || -e "$EXPECTED2" ]]; then
    echo "ERROR: fixture exists; refusing overwrite: $BASE"; exit 2
  fi
  mkdir -p "$SOURCE/Subfolder" "$SOURCE/EmptyFolder"
  printf 'Unchanged content\n' > "$SOURCE/common.txt"
  printf 'Version 1 content\n' > "$SOURCE/changed.txt"
  printf 'Only in version 1\n' > "$SOURCE/only-original.txt"
  printf 'Nested content\n' > "$SOURCE/Subfolder/document.md"
  printf 'Unicode path\n' > "$SOURCE/café-測試.txt"
  printf '\000\001\002\377' > "$SOURCE/sample.bin"
  ditto "$SOURCE" "$EXPECTED1"
  touch "$BASE/.prepared"
  echo "Source: $SOURCE"
  echo "FIRST: use PathAtlas to run and COMPLETE incremental backup v1."
  ;;
mutate)
  if [[ ! -f "$BASE/.prepared" || -f "$BASE/.mutated" || ! -f "$SOURCE/only-original.txt" || -L "$SOURCE/only-original.txt" ]]; then
    echo "ERROR: unexpected state, prepare first and mutate once"; exit 2
  fi
  printf 'Version 2 content\n' > "$SOURCE/changed.txt"
  printf 'Only in version 2\n' > "$SOURCE/new.txt"
  rm -- "$SOURCE/only-original.txt"
  ditto "$SOURCE" "$EXPECTED2"
  touch "$BASE/.mutated"
  echo "NOW: run a fresh preview and COMPLETE incremental backup v2."
  ;;
verify)
  if [[ "$#" -ne 3 ]]; then echo "Usage: $0 verify v1|v2 /path/to/restored/root"; exit 2; fi
  expected=""
  case "$2" in v1) expected="$EXPECTED1";; v2) expected="$EXPECTED2";; *) exit 2;; esac
  if [[ ! -d "$expected" || ! -d "$3" || -L "$3" ]]; then echo "ERROR: invalid restore root"; exit 2; fi
  if diff -rq "$expected" "$3"; then
    echo "PASS: complete restored file contents and structure match $2"
  else
    echo "FAIL: restore differs from expected $2"; exit 1
  fi
  ;;
status)
  echo "Fixture source: $SOURCE"
  echo "Version 1 expected: $EXPECTED1"
  echo "Version 2 expected: $EXPECTED2"
  ;;
*)
  echo "Usage: bash scripts/v1-uat-fixtures.sh prepare|mutate|status|verify v1|v2 /restored/root"; exit 2
  ;;
esac
