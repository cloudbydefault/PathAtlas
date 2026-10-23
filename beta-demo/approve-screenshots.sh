#!/usr/bin/env bash
# Move reviewed staging captures into screenshots/ for git commit.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGING="${ROOT}/screenshots/staging"
FINAL="${ROOT}/screenshots"
VALIDATOR="${ROOT}/beta-demo/validate-screenshot.sh"

source "$VALIDATOR"

required=(
  01-overview.png
  02-explorer.png
  03-file-types.png
  04-intelligence.png
  06-compare.png
  07-timeline.png
  08-reports.png
)

optional=(05-apple-ai.png)

if [[ ! -d "$STAGING" ]]; then
  echo "ERROR: No staging folder at ${STAGING}. Run capture-screenshots.sh first." >&2
  exit 1
fi

echo "==> Re-validating staging captures (automated checks only — you must visually review privacy/UI)"
for f in "${required[@]}"; do
  if [[ ! -f "${STAGING}/${f}" ]]; then
    echo "ERROR: Missing required staging file ${f}" >&2
    exit 1
  fi
  validate_screenshot "${STAGING}/${f}" "$f"
done

for f in "${optional[@]}"; do
  if [[ -f "${STAGING}/${f}" ]]; then
    validate_screenshot "${STAGING}/${f}" "$f"
  fi
done

mkdir -p "$FINAL"
for f in "${STAGING}"/*.png; do
  [[ -e "$f" ]] || continue
  base="$(basename "$f")"
  cp -f "$f" "${FINAL}/${base}"
done

echo ""
echo "SUCCESS: Approved PNGs copied to ${FINAL}/"
echo "Next: visually confirm fictional demo data only, then:"
echo "  cd \"${ROOT}\" && git add screenshots/*.png README.md && git status && git commit -m \"Add reviewed beta marketing screenshots\" && git push"
