#!/usr/bin/env bash
# Validate a captured PathAtlas window PNG (dimensions, size, forbidden path leaks).
set -euo pipefail

validate_screenshot() {
  local file="$1"
  local label="${2:-screenshot}"

  if [[ ! -f "$file" ]]; then
    echo "ERROR: Missing capture file for ${label}: ${file}" >&2
    return 1
  fi

  local w h bytes
  w="$(sips -g pixelWidth "$file" 2>/dev/null | awk '/pixelWidth:/ {print $2}')"
  h="$(sips -g pixelHeight "$file" 2>/dev/null | awk '/pixelHeight:/ {print $2}')"
  bytes="$(stat -f '%z' "$file" 2>/dev/null || stat -c '%s' "$file")"

  if [[ -z "$w" || -z "$h" ]]; then
    echo "ERROR: Could not read dimensions for ${label}" >&2
    return 1
  fi
  if [[ "$w" -lt 900 || "$h" -lt 550 ]]; then
    echo "ERROR: ${label} window capture too small (${w}×${h}px). Expected PathAtlas main window." >&2
    return 1
  fi
  if [[ "$bytes" -lt 120000 ]]; then
    echo "ERROR: ${label} file too small (${bytes} bytes) — likely blank or wrong target." >&2
    return 1
  fi

  local forbidden_patterns=(
    '/Library/Application Support/PathAtlas'
    'PycharmProjects'
    'Desktop/'
    'Documents/'
    '.ssh/'
    'outlook.fr'
  )
  local allowed_demo='/tmp/PathAtlasBetaDemo'

  if command -v strings >/dev/null 2>&1; then
    local blob
    blob="$(strings "$file" 2>/dev/null || true)"
    for pat in "${forbidden_patterns[@]}"; do
      if printf '%s\n' "$blob" | grep -Fq "$pat"; then
        echo "ERROR: ${label} may contain private path text (${pat}). Rejecting capture." >&2
        return 1
      fi
    done
    if printf '%s\n' "$blob" | grep -E '/Users/[^/]+/' | grep -vq "$allowed_demo"; then
      if printf '%s\n' "$blob" | grep -E '/Users/[^/]+/' >/dev/null 2>&1; then
        echo "ERROR: ${label} may contain /Users/… paths outside demo fixtures." >&2
        return 1
      fi
    fi
  fi

  echo "  OK: ${label} (${w}×${h}px, ${bytes} bytes)"
  return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  validate_screenshot "$1" "${2:-$1}"
fi
