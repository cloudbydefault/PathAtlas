#!/usr/bin/env bash
# Removes only confirmed PathAtlas test fixture roots from the REAL user workspace.json.
# Backs up workspace.json first. Does not touch non-test roots or user folders on disk.
set -euo pipefail

WS="${HOME}/Library/Application Support/PathAtlas/workspace.json"
INDICES="${HOME}/Library/Application Support/PathAtlas/indices"
BACKUP="${WS}.bak.$(date +%Y%m%d-%H%M%S)"
PREFIX="PathAtlasExplorerSmoke-"

if [[ ! -f "$WS" ]]; then
  echo "No workspace file at $WS — nothing to prune."
  exit 0
fi

echo "==> Backing up workspace to $BACKUP"
cp "$WS" "$BACKUP"

python3 <<PY
import json, os, sys
path = os.path.expanduser("$WS")
indices = os.path.expanduser("$INDICES")
prefix = "$PREFIX"
with open(path) as f:
    data = json.load(f)
roots = data.get("roots", [])
kept, removed = [], []
for r in roots:
    name = r.get("displayName", "")
    if name.startswith(prefix):
        removed.append(r)
    else:
        kept.append(r)
if not removed:
    print("No test fixture roots (prefix %s) found — workspace unchanged." % prefix)
    sys.exit(0)
data["roots"] = kept
with open(path, "w") as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write("\n")
print("Removed %d test fixture root(s):" % len(removed))
for r in removed:
    rid = r.get("id")
    print("  -", r.get("displayName"), rid)
    if rid and os.path.isdir(indices):
        db = os.path.join(indices, rid + ".sqlite")
        if os.path.isfile(db):
            os.remove(db)
            print("    deleted index", db)
print("Kept %d root(s). Backup: $BACKUP" % len(kept))
PY
