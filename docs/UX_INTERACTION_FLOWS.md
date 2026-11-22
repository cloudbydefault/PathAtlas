# PathAtlas — Interaction Flows (v1)

Flows describe **user steps**, **system behavior**, and **failure recovery**. All backup/archive flows remain non-destructive to Mac sources unless Mirror (future, advanced) is explicitly confirmed.

---

## Flow A — First launch → set up archive

1. User opens app → **Home** with Mac storage card populated.
2. Archive card shows **“Choose your archive drive”** (no fake capacity).
3. User taps **Set up archive** → navigates to **Backup & Sync** → **Choose archive** (folder picker).
4. Path persisted in `workspace.json` → `archivePreferences.destinationPath` (additive schema).
5. User returns Home → archive card shows volume name + capacity if mount readable.

**Recovery:** Path invalid → **Reconnect** reopens picker; never deletes prior catalog on disk.

---

## Flow B — Preview archive update (Dashboard quick action)

1. User taps **Preview archive update** on Home.
2. If archive or source missing → navigate Backup & Sync with inline hint (no modal error code).
3. If `backupStudio.sourcePath` empty → pre-fill from selected Explorer root when available.
4. User taps **Refresh preview** in Backup & Sync → `buildPreview()` → plan counts displayed.
5. Optional: Dashboard could show pending counts **only after** a successful preview in session (stored in `BackupStudioModel.plan`).

**No auto-preview on every Dashboard appear** (performance + honest “pending” semantics).

---

## Flow C — Run archive update (Backup & Sync)

1. Choose source (Explorer default or picker).
2. Choose archive (persisted preference).
3. Review summary: new / updated / unchanged / removed-but-preserved.
4. Expand **Advanced** → optional verify file contents toggle.
5. **Start archive update** → progress; **Cancel** → journal incomplete.
6. Result summary → success or actionable errors.

**Resume:** Start again picks up incomplete journal (existing v0.9 behavior).

---

## Flow D — Archive disconnected

1. Home archive card: status **Not connected** (volume not readable).
2. Shows last known path (truncated) from preferences.
3. **Reconnect** → folder picker → update bookmark path.
4. Catalog on disk unchanged; restore available when volume returns.

---

## Flow E — Explore folder

1. Quick action **Explore folder** → Explorer.
2. Empty: drop zone + Add button.
3. Drop folder → bookmark + scan → “Analyzing folder…”
4. Complete → tree/table browse.
5. **Understand this folder** → Inspector intelligence (optional).

---

## Flow F — Analyze storage

1. Quick action → **Storage Manager**.
2. Shows workspace-wide largest directories/files from completed scans.
3. Tap row → Explorer selects root/node when resolvable.
4. Cleanup disabled with explanation until Trash workflow ships.

---

## Flow G — History: restore file content vs metadata

1. **History & Reports** → read banner on distinction.
2. **Archive versions** tab: lists catalog sources when archive path valid.
3. User selects version → **Restore in Backup & Sync** (deep link sets restore mode).
4. **Timeline** tab: metadata snapshots only — copy warns before expecting file recovery.

---

## Flow H — Export inventory (Explorer contextual)

1. User selects folder in Explorer.
2. Toolbar / inspector: **Export inventory** → History → Reports with root pre-selected (future); Step C may use Reports section directly.

---

## Keyboard

| Shortcut | Action |
|----------|--------|
| ⌘⇧O | Add folders |
| Return on sidebar | Navigate sections (system) |
| ⌘I | Inspector (existing) |

---

## Acceptance (interaction)

- Every error screen offers **one** recovery action.
- No control advances state without backend success (e.g. no “success” toast on failed manifest).
- Mirror/destructive path not reachable from default UI in Step B.

---

## Related

- [UX_SCREEN_SPECIFICATIONS.md](UX_SCREEN_SPECIFICATIONS.md)
- [PRODUCT_VISION_V1.md](PRODUCT_VISION_V1.md)