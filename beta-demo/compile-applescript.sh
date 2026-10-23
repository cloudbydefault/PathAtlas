#!/usr/bin/env bash
# Compile beta screenshot AppleScript; exit non-zero on syntax errors.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${ROOT}/beta-demo/applescript/demo-automation.applescript"
OUT_DIR="${ROOT}/beta-demo/capture-log"
OUT="${OUT_DIR}/demo-automation.scpt"

mkdir -p "$OUT_DIR"

if [[ ! -f "$SRC" ]]; then
  echo "ERROR: Missing AppleScript source: ${SRC}" >&2
  exit 1
fi

TMP="${OUT_DIR}/demo-automation.compile-test.applescript"
cp "$SRC" "$TMP"

if ! osacompile -o "$OUT" "$TMP" 2>"${OUT_DIR}/osacompile.err"; then
  echo "ERROR: AppleScript compilation failed for demo-automation.applescript" >&2
  echo "---- osacompile ----" >&2
  cat "${OUT_DIR}/osacompile.err" >&2
  echo "---- source: ${SRC} ----" >&2
  exit 1
fi

rm -f "$TMP" "${OUT_DIR}/osacompile.err"
echo "OK: compiled ${OUT}"
