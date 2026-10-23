#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> bash -n capture-screenshots.sh"
bash -n "${ROOT}/beta-demo/capture-screenshots.sh"

echo "==> osacompile demo-automation.applescript"
/bin/bash "${ROOT}/beta-demo/compile-applescript.sh"

echo "OK: capture syntax tests passed"
