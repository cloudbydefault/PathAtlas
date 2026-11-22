# PathAtlas — Redesign Architecture Audit

**Status:** Architecture audit for review — **no code changes in this deliverable**  
**Branch reviewed:** `feature/backup-studio-v0.9` (Backup Studio atop v0.8.0 stack)  
**Date:** 2026-03-21

## Executive summary

PathAtlas already contains **most building blocks** for the new vision: security-scoped workspace roots, SQLite file inventories, comparison engine, metadata timeline snapshots, report export, and a modular Backup Studio (v0.9). The main gaps are **product composition** (navigation and onboarding centered on archive jobs), **persistence for multi-source archive jobs**, **mirror/destructive mode**, **operation logs**, **bookmark scoping during long archive I/O**, **Storage Manager cleanup**, and **separating “index history” from “file archive history”** in the UI.

`WorkspaceModel` is a **facade that should shrink** over milestones; archive state should not remain only on `BackupStudioModel`.

---

## Current application shell

| Component | Location | Notes |
|-----------|----------|--------|
| App entry | `PathAtlasApp.swift` | Single `WorkspaceModel` `@State` |
| Shell | `MainWindowView.swift` | `NavigationSplitView`: sidebar + detail + inspector |
| Sections | `AppSection.swift` | 8 cases: overview, explorer, fileTypes, intelligence, compare, timeline, reports, backupStudio |
| Sidebar | `SidebarView.swift` | Navigate + Workspace roots + summary counts |
| Design system | `DesignTokens.swift`, `PACard`, `PAContentBackground` | Reuse for redesign |

**Assessment:** Shell is **reusable**. Redesign should introduce a new `AppSection` grouping (or phased enum migration) mapping old sections → five pillars without deleting routes immediately (feature flags or parallel enum cases).

---

## Workspace and roots

| Component | Responsibility |
|-----------|----------------|
| `WorkspaceModel` | Roots, scans, explorer, intelligence, compare, timeline, reports, backup studio |
| `WorkspacePersistence` + `workspace.json` | Root records with bookmark data |
| `SecurityScopedBookmarkService` | Create/resolve bookmarks; `startAccessing` / `stopAccessing` per root during scan |
| `OverlapDetector` | Warnings when roots nest |

**Reuse unchanged**

- Bookmark create/resolve/stop pattern for **Mac sources**.
- Root list UI pattern in sidebar.
- `PathUtilities.standardizedPath` for stable keys.
- `PathAtlasStoragePaths` isolation for tests (`PATHATLAS_STORAGE_ROOT`, XCTest temp).

**Refactor**

- Extract archive-specific state from `WorkspaceModel` → `ArchiveWorkspaceModel` or `ArchiveJobController` (@Observable).
- Add persisted **Archive Volume** bookmark (4 TB) separate from per-source roots.
- **Onboarding** model: first-run flags in workspace JSON or small `onboarding.json` (no touch to production data until user opts in).

**Replace / new**

- **ArchiveJob** entity: `{ jobID, sourceBookmark, archiveRootBookmark, relativeDestination, policy, lastRun, … }`.
- **Reconnect service:** detect `bookmark resolution failed` / volume not mounted; surface on Dashboard.

---

## SQLite indexing and scanning

| Component | Responsibility |
|-----------|----------------|
| `IndexBuildScanner` | Walk filesystem → `SQLiteIndexDatabase` |
| `IndexStore` | Per-root `indices/{uuid}.sqlite` |
| `FileInventoryScanOptions` | Hidden files, packages, symlinks policy in scanner |
| `WorkspaceAggregateCalculator` | Rollups, largest folders, overlap exclusion |
| Explorer UI | Outline, table, search, navigation planner |

**Reuse unchanged**

- Full index pipeline for **Folder Explorer** and **Storage Manager** analytics.
- `largestDirectories` / search SQL for dashboards.
- Cancellation on scan tasks (`WorkspaceModel` scan tasks).

**Refactor**

- Optional **shared walk** between index refresh and archive preview (performance); today `BackupPlanBuilder` and index scan **duplicate** tree walks — coordinate via a `FilesystemInventoryWalk` protocol later, not urgent.

**Do not confuse with archive**

- Index DB is **metadata only** — safe to rebuild by rescan; not a backup of file contents.
- `IndexSnapshotStore` stores **SQLite backups of index metadata** — valuable for **History & Reports**, not file recovery.

---

## Compare and Timeline

| Component | Responsibility |
|-----------|----------------|
| `DirectoryComparisonService` | Diff two indexed scopes (relative paths, sizes, mtimes from DB) |
| `DirectoryComparisonCache` | Invalidate on rescan |
| `IndexSnapshotStore` | Per-root snapshot DBs, retention, manifest |
| Timeline UI | Snapshot list, compare A/B |

**Reuse unchanged**

- Comparison engine for **History & Reports** (“what changed on Mac since last week?”).
- Snapshot retention policies.

**Refactor (UI only later)**

- Fold Compare + Timeline under **History** with sub-tabs: *Index timeline* vs *Archive versions* (different data sources).

**Replace / new**

- Archive version browser should read **BackupManifest / BackupCatalog**, not SQLite index snapshots.

---

## Reports and inventory export

| Component | Responsibility |
|-----------|----------------|
| `ReportGenerator`, `ReportDataProvider` | HTML, PDF, Markdown, CSV, JSON |
| `ReportsView` | Type/format selection, preview |

**Reuse unchanged**

- Export pipelines for troubleshooting narratives (games, mods, app bundles).
- Privacy controls in reports.

**Refactor**

- Add report templates emphasizing **inventory for unfamiliar projects** (default sections tuned for Explorer workflow).

---

## Backup Studio v0.9 (Archive foundation)

| Component | Responsibility |
|-----------|----------------|
| `BackupPathSafety` | Source/dest overlap, `sourceKey` |
| `BackupCopyEngine` | Enumerate, atomic `.pathatlas-partial` copy, optional verify |
| `BackupPlanBuilder` | New/changed/unchanged/removed |
| `BackupManifestStore` | `catalog.json`, per-version manifest/journal/payload |
| `BackupService` | Copy once, incremental, resume |
| `BackupRestoreService` | `contentRef` resolution across versions |
| `BackupVerificationService` | SHA-256 streaming |
| `BackupStudioView` / `BackupStudioModel` | UI |

**Reuse unchanged (core archive semantics)**

- **Default incremental behavior already matches** “archive-preserving”: `removedFromSource` without deleting old payloads; `contentRef` for unchanged files; no hard links.
- Path safety, journal, resume validation (v0.9).
- Test suite `BackupStudioTests` (isolated temp only).

**Refactor**

- Rename user-facing **Backup Studio** → **Backup & Sync**; align copy modes with product language (Archive Job vs Copy Once).
- Wire **security-scoped access** for source + archive volume for entire job duration (today: partial — panel access only).
- **Operation log** JSONL per job (new file alongside journal).
- **Dry-run** flag: plan builder without `BackupService` writes (preview today exists but not logged as formal dry-run).

**Replace / new**

- **Mirror mode:** new plan entry kind `deletionOnDestination` + executor that deletes only after confirmation; never merge with default incremental.
- **Per-job configuration** persisted in catalog (not only last-used UI strings in `BackupStudioModel`).
- **Rsync backend** (optional): see below.

---

## Archive data model (proposed)

Evolution of existing v0.9 on-disk layout (backward compatible):

```
{archiveVolume}/
  .pathatlas-backup-studio/          # keep name v1 for compatibility; alias "Archive Library" in UI
    archive-home.json                 # NEW: volume bookmark id, display name, schema version
    catalog.json                      # BackupCatalog + job metadata extensions
    jobs/
      {jobID}.json                    # NEW: source bookmark ref, policy, schedule hints
    sources/
      {sourceKey}/                    # existing
        v0001/
          manifest.json
          journal.json
          operations.log.jsonl        # NEW
          payload/
```

### History semantics

| Layer | What it stores | Recovery |
|-------|----------------|----------|
| **Archive version** (`manifest` + `payload`) | File **content** per version | `BackupRestoreService` |
| **Index snapshot** | Metadata DB copy | Rebuild folder structure view only |
| **Index live** | Current inventory | Rescan |

### Policy enum (proposed)

```text
ArchivePolicy.preservingIncremental   // default — current behavior
ArchivePolicy.copyOnce              // one-shot to user path (no catalog version chain)
ArchivePolicy.mirror                  // advanced — deletions on destination with preview
```

---

## Security-scoped bookmarks and entitlements

| Item | Current state |
|------|----------------|
| `PathAtlas.entitlements` | **Empty plist** — app is **not App Sandbox** today |
| Bookmarks | Per workspace root; accessed during scan in `WorkspaceModel` |
| Backup jobs | Folder pickers; **no** sustained `startAccessing` on archive volume |

**Implications**

- **Direct sale / Developer ID:** Empty entitlements favor full disk access user grants via panels — appropriate for 4 TB USB archives.
- **Mac App Store:** Would require sandbox + security-scoped bookmarks for **all** I/O; rsync subprocess and arbitrary paths are restricted — likely **Swift-only engine** unless a sandboxed XPC helper is designed.

**Reuse unchanged**

- `SecurityScopedBookmarkService` API.

**Refactor**

- `ScopedAccessSession` type: RAII wrapper holding multiple URLs (source, archive, restore dest) for job lifetime.
- Persist archive volume bookmark in `archive-home.json`.

---

## Storage Manager (gap analysis)

| Capability | Current state |
|------------|----------------|
| Largest folders | `OverviewDashboardView`, SQL rollups |
| Largest files | Reports + DB queries |
| Bundle detection | Index metadata / packages |
| Cleanup / Trash | **Not implemented** |
| Duplicate detection | Not implemented |

**Reuse:** `WorkspaceAggregateCalculator`, index SQL, `PAMetricCard` UI.

**New:** `StorageCleanupService` — trash only, confirmation sheet, dependency on active bookmark scope; never run during archive job on same paths without lock.

---

## Copy engine: Swift native vs optional rsync

| Criterion | Native (`BackupCopyEngine`) | Optional `rsync` |
|-----------|----------------------------|------------------|
| Robocopy on macOS | N/A — GUI maps to Swift policies | rsync ≈ incremental + delete flags (`--delete`) |
| Permissions / xattr | `FileManager` + best-effort; explicit limits in docs | Often better on APFS/HFS+ when available |
| Packaging / App Store | Fully in-process | Requires bundling rsync or non-sandbox helper |
| Verification | Integrated SHA-256 | Requires separate verify pass |
| Cancel / resume | Journal + partial files | rsync partial exists but different semantics |
| User trust | Single codebase | Two code paths to test |

**Recommendation:** **Primary engine remains Swift** (v0.9 base). Prototype rsync as **optional advanced backend** only for non-sandbox builds; mirror mode must share the same **deletion preview** UI regardless of backend.

---

## Intelligence / AI (existing)

| Component | Notes |
|-----------|--------|
| `FolderIntelligence*`, `DeepScan*`, `SystemLanguageModel` | Fully built v0.5–v0.5.1 |

**Reuse unchanged** in code; **demote in navigation** per product vision. Evidence packaging remains available from inspector for power users.

---

## Tests and storage isolation

| Test area | Files | Isolation |
|-----------|-------|-----------|
| Storage | `PathAtlasStorageIsolationTests` | No Application Support in XCTest |
| Backup | `BackupStudioTests` | Temp dirs only |
| Index / compare / reports | Dedicated suites | Fixtures + `PATHATLAS_STORAGE_ROOT` |
| UI smoke | `PathAtlasUITests` | Explorer smoke |

**Reuse unchanged:** `PathAtlasStoragePaths` test routing.

**New tests (strategy):**

- Archive job CRUD without touching production support.
- Mirror preview produces deletion list; **no delete** in default incremental tests.
- Bookmark stale simulation (mocked resolution failure).
- Trash cleanup uses temp homedir only.

---

## Risk analysis — backup integrity

| Risk | Mitigation |
|------|------------|
| Destination inside source | Existing `BackupPathSafety` — extend tests |
| Symlink escape on restore/copy | Harden `BackupCopyEngine` + mirror executor; path canonicalization |
| Incomplete version promoted | `isComplete` gate on restore (existing); resume revalidates payload |
| Mirror deletes wrong files | Separate policy; two-step confirm; dry-run mandatory |
| Stale index used as preview | Plan builder always walks live FS (existing); label index-assisted hints separately |
| Concurrent index rescan + archive | Job lock or documented “file changed during run” warnings |
| xattr / resource fork loss | Document; optional future `cp -X` style copy flags |
| External disconnect mid-job | Journal + incomplete manifest; Dashboard reconnect |

---

## Reuse vs refactor vs replace (matrix)

| Area | Verdict |
|------|---------|
| NavigationSplitView shell | **Reuse** |
| Design tokens / PACard | **Reuse** |
| Workspace roots + bookmarks | **Reuse** + extend archive volume |
| SQLite index + Explorer | **Reuse** |
| DirectoryComparisonService | **Reuse** (History) |
| IndexSnapshotStore | **Reuse** (metadata history) |
| Report export | **Reuse** |
| Backup Studio services | **Reuse** → rename & extend (mirror, logs, scoping) |
| `WorkspaceModel` monolith | **Refactor** (split archive / storage) |
| Intelligence sidebar prominence | **Refactor UX** (demote) |
| Storage cleanup | **Replace** (new service) |
| Onboarding | **Replace** (new) |
| Robocopy / rsync | **Replace** with native policies (+ optional rsync later) |

---

## Proposed screen flows (wire-level)

### Backup & Sync — Archive Job detail

```text
[ Source ▾ ] [ Archive volume ▾ ]  Policy: Preserving incremental ▾
┌ Preview ────────────────────────────────────────┐
│ New 42 │ Changed 3 │ Unchanged 12k │ Removed 1 │
│ Would delete on archive: 0                        │
└─────────────────────────────────────────────────┘
[ Dry run ] [ Verify SHA-256 ☐ ] [ Start ] [ Cancel ]
──────────── progress / operation log ─────────────
```

### Mirror (advanced) — gated sheet

```text
⚠ Destination will be modified to match source.
Files to DELETE on archive (17):  [list]…
[ ] I understand deletions are permanent on the archive copy
[ Cancel ] [ Run mirror ]
```

---

## Related documents

- [PRODUCT_VISION_V1.md](PRODUCT_VISION_V1.md)
- [REDESIGN_MIGRATION_PLAN.md](REDESIGN_MIGRATION_PLAN.md)
- [BACKUP_STUDIO.md](BACKUP_STUDIO.md) — current v0.9 behavior
- [BACKUP_STUDIO_PLAN.md](BACKUP_STUDIO_PLAN.md) — v0.9 phase checklist