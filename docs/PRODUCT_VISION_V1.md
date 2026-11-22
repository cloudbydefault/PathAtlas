# PathAtlas — Product Vision v1

**Status:** Proposed direction (audit phase — no implementation yet)  
**Baseline:** v0.8.0 beta (`main` / tag `v0.8.0-beta.1` unchanged); v0.9 Backup Studio on `feature/backup-studio-v0.9`  
**Date:** 2026-03-21

## One-sentence product

PathAtlas is a native macOS companion for a **1 TB Mac → 4 TB archive** workflow: **safe incremental archiving** as the default path, **deep folder inventories** for troubleshooting unfamiliar software and projects, and **storage insight** with conservative cleanup — without treating AI as the primary experience.

## The three connected functions

| Function | User job | Primary outcome |
|----------|-----------|-----------------|
| **Archive Management** | Keep an external archive current with Mac sources | Versioned, verifiable copies; source deletes do **not** remove archive content by default |
| **Folder Explorer** | Drop folders, understand structure and filenames | Persistent SQLite inventory, search, exports for support and modding workflows |
| **Storage Manager** | Find what uses space on Mac or archive | Dashboards, largest items, controlled **trash-based** cleanup with confirmation |

**Primary workflow:** Archive Management (schedule is manual in v1; no cloud).

## Core principles

1. **Non-destructive by default** — Incremental archive runs add and update; they record removals on the source as history but **retain** prior payload bytes until explicit policy says otherwise.
2. **Destructive mirror is advanced** — True “make destination match source” (Robocopy `/MIR`-style) requires a **deletion preview**, explicit confirmation, and separate operation type — never the default.
3. **Trust through verification** — Optional SHA-256 content checks; logs distinguish copied, verified, skipped, failed, and cancelled.
4. **Local-only** — No telemetry, no cloud APIs; permissions via macOS bookmarks and open panels.
5. **Honest limits** — Symlinks, APFS metadata, xattrs, resource forks, and disconnected volumes are handled explicitly with documented limitations.

## Target hardware story

| Role | Typical size | PathAtlas role |
|------|----------------|----------------|
| Mac (source) | ~1 TB internal | Onboarded home folders and user-chosen sources; indexed for Explorer and Storage Manager |
| Archive (destination) | ~4 TB external | Identified once, reconnected via bookmark; hosts `.pathatlas-backup-studio/` (evolving to **Archive Library**) per source |

## Robocopy-inspired controls (macOS-native)

Robocopy is **not** available on macOS. PathAtlas implements analogous **concepts** in Swift:

| Robocopy idea | PathAtlas v1 intent |
|---------------|---------------------|
| Default copy / update | **Archive-preserving incremental** (current Backup Studio incremental) |
| `/L` list only | **Dry-run preview** before run |
| `/MIR` mirror | **Advanced mirror mode** — deletes on archive only after preview + confirm |
| `/Z` restartable | **Resume journal** (partially implemented v0.9) |
| `/MT` multithreaded | Future: bounded concurrency for large trees (careful with APFS) |
| Retry on failure | Per-file retry with operation log |
| Logging | Persistent **operation log** per job (to be added) |

Optional **rsync** backend may be offered later for power users (see [REDESIGN_ARCHITECTURE.md](REDESIGN_ARCHITECTURE.md)); it is not required for v1.

## Proposed navigation (experience, not relabeling only)

Five top-level areas replace the current eight sidebar sections **over time**, without a big-bang UI rewrite:

```
┌─────────────────────────────────────────────────────────────┐
│  PathAtlas                                    [Inspector] │
├──────────────┬──────────────────────────────────────────────┤
│ Dashboard    │  Archive health, last jobs, reconnect hints │
│ Backup & Sync│  Jobs, preview, run, verify, restore        │
│ Explorer     │  Roots, tree, search, selection             │
│ Storage      │  Largest items, bundles, cleanup (trash)      │
│ History      │  Reports, exports, index snapshots, diffs   │
├──────────────┤                                              │
│ Workspace    │  Indexed roots (unchanged concept)           │
│ roots        │                                              │
└──────────────┴──────────────────────────────────────────────┘
```

### Dashboard

- **First-run:** Mac home-folder onboarding (explicit permission for `~/Documents`, `~/Pictures`, etc. — user picks, not silent full-disk).
- **Archive status:** External volume mounted? Bookmark stale? Last successful archive per source.
- **Quick actions:** Run archive, open Explorer on last failed path, view latest report.
- Reuses aggregate stats from `WorkspaceAggregateStats` and future **ArchiveJob** summaries.

### Backup & Sync

- Renamed/evolved **Backup Studio**: Copy Once, Incremental Archive (default), Restore, and **Mirror (advanced)**.
- **Independent jobs** per source folder → destination archive (and optional mirror target path).
- Robocopy-like panel: dry-run, verify, retry policy, include/exclude patterns (future), operation log.

### Explorer

- Unchanged core: drop multiple roots, scan, outline/table, inspector, file types.
- Default context for “what’s on disk” when troubleshooting games/apps; exports feed History & Reports.

### Storage Manager

- Interactive charts/tables: largest files, directory rollups, `.app` bundles (from index metadata).
- **Cleanup:** Move to Trash (`NSURL.trashItem` / `FileManager.trashItem`) never immediate delete; confirmation and preview of affected paths.
- Scope: Mac sources first; archive read-mostly analysis second.

### History & Reports

- **Reports** (HTML/PDF/CSV/…) — inventory for sharing.
- **Index Timeline** — metadata snapshots of structure over time (not a substitute for file archive).
- **Compare** — diff two indexed scopes or snapshot pairs; useful for “what changed before I archive?”

### Deprioritized in primary UX (retained in codebase)

- **Intelligence / AI** — moved to inspector or advanced; not a sidebar pillar in v1 vision.
- **File Types** — absorbed into Explorer or Storage Manager over time.

## User journeys (source → archive)

### Journey A — Initial archive of `~/Documents/GameMods`

1. Onboarding or Backup & Sync → Add source (bookmark).
2. Choose 4 TB volume as **Archive Home** (bookmark).
3. Create **Archive Job**: source = GameMods, policy = **preserving incremental**.
4. Dry-run preview → Start → progress + optional SHA-256 → operation summary.
5. Explorer optionally indexes source for inventory (parallel concern).

### Journey B — Weekly incremental

1. Dashboard shows “GameMods — last run 7 days ago”.
2. Open job → preview: 12 new, 3 changed, 0 to delete on archive (default).
3. Run; unchanged files via manifest `contentRef` (no redundant copy).

### Journey C — Source file deleted

1. User removes a mod folder on Mac.
2. Incremental records `removedFromSource`; **archive payload for prior versions retained**.
3. Restore UI can still recover file from version N.

### Journey D — Advanced mirror (explicit)

1. User selects **Mirror to folder X** (not default job type).
2. Preview lists **files that would be deleted on destination** to match source.
3. Typed confirmation → run; log every deletion.

### Journey E — Storage cleanup on Mac

1. Storage Manager → largest folders under onboarded home.
2. Select bundle → preview → Move to Trash → confirm.

## Success criteria (product)

- User can maintain a **4 TB archive** from multiple Mac sources with **default non-destructive** behavior.
- User can **restore historical file content** from a completed archive version.
- User can **index and export** folder inventories without rescanning cloud services.
- User can **find large items** and trash them with confirmation — without PathAtlas deleting sources during archive runs.
- v0.8.0 user data, bookmarks, indices, and existing backup folders remain valid through migration.

## Out of scope for v1 vision doc

- Automated scheduled backups (manual initiation remains).
- App Store submission decisions (architecture keeps options open).
- Rewriting Git history or publishing new GitHub releases/tags during redesign audit.

## Related documents

- [REDESIGN_ARCHITECTURE.md](REDESIGN_ARCHITECTURE.md) — reuse vs refactor, data models, copy engines.
- [REDESIGN_MIGRATION_PLAN.md](REDESIGN_MIGRATION_PLAN.md) — milestones, tests, risks.