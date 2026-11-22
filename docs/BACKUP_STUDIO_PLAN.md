# Backup Studio — v0.9.0 implementation plan

**Branch:** `feature/backup-studio-v0.9`  
**Baseline:** v0.8.0 (`MARKETING_VERSION` 0.8.0, tag `v0.8.0-beta.1` unchanged on `main`)  
**Guardrails:** No changes to published GitHub beta release; no production Application Support mutation in tests.

## Architecture audit (Phase 0)

| Area | Integration approach |
|------|----------------------|
| Navigation | New `AppSection.backupStudio` alongside Compare / Timeline |
| Design | `PathAtlasDesign`, `PACard`, `PAEmptyStateView`, existing spacing/typography |
| Explorer context | Default source from `WorkspaceModel.selectedIndexedNode` when path resolves to directory/file |
| Bookmarks | Reuse `SecurityScopedBookmarkService` + scope URLs for source/destination during jobs |
| Index | Optional **hint** for preview counts only; plan builder always re-walks filesystem |
| Compare / Timeline | No duplication; Backup is separate SQLite-free manifest JSON under destination |

## On-disk layout (incremental)

```
{userDestination}/
  .pathatlas-backup-studio/
    catalog.json                 # BackupCatalog (sources + versions)
    sources/
      {sourceKey}/               # stable hash of normalized source path
        v0001/
          manifest.json          # BackupManifest (completed only)
          journal.json             # BackupResumeJournal while running
          payload/                 # file contents for this version (relative paths)
        v0002/
          ...
```

- **Unchanged files** in v2+ reference prior version payload paths in manifest (`contentRef`), never hard-linked writable.
- **Copy Once** writes directly to user-chosen folder (no `.pathatlas-backup-studio` wrapper).

## Change detection (documented)

1. Walk source tree; for each file, read size, mtime, kind (file / symlink / directory).
2. Compare to prior manifest entry for same relative path.
3. **Unchanged:** prior `contentSHA256` present and matches freshly computed SHA-256 (or streaming hash for large files during job).
4. **Changed:** path exists but digest differs, kind differs, or metadata-only match without stored digest (treated as changed with UI note).
5. **New:** path absent from prior manifest.
6. **Removed:** manifest path missing from source → `removedFromSource` flag; prior payloads retained.

Size+mtime alone **never** marks content verified; it may queue a file for hashing/cop...

## Phased delivery (this branch)

| Phase | Deliverable | Status |
|-------|-------------|--------|
| 0 | Branch, plan, version 0.9.0 dev | Done |
| 1 | Sidebar + BackupStudioView shell (3 modes) | Done |
| 2 | `BackupCopyEngine`, path safety | Done |
| 3 | Manifest, incremental versioning | Done |
| 4 | `BackupPlanBuilder` preview | Done |
| 5 | `BackupVerificationService` (SHA-256) | Done |
| 6 | `BackupResumeJournal` + auto-resume | Done |
| 7 | `BackupRestoreService` + Restore UI | Done |
| 8 | Bookmark scoping in job runner | Partial |
| 9 | Modular files per naming table | Done |
| 10 | `BackupStudioTests` | Done (7 tests) |
| 11 | Manual UAT script in docs | Documented |
| 12 | `docs/BACKUP_STUDIO.md`, no GitHub release | Done |

## Component map

| Type | Responsibility |
|------|----------------|
| `BackupJob` | Runtime job identity, phase, progress, cancellation |
| `BackupPlan` | Preview: counts, bytes, entries, warnings |
| `BackupPlanBuilder` | Filesystem walk + manifest diff |
| `BackupService` | Orchestrates copy / incremental / resume |
| `BackupManifestStore` | Catalog + version manifests (Codable JSON) |
| `BackupVerificationService` | Optional SHA-256 source/dest |
| `BackupResumeJournal` | Durable per-version journal |
| `BackupRestoreService` | Resolve refs, copy to restore destination |
| `BackupStudioModel` | UI state + calls services |
| Views | Copy Once / Incremental / Restore sections |

## Risks / limitations (v0.9)

- Resource forks / xattrs: best-effort `FileManager` copy; not all volumes support full metadata propagation.
- Very large files: hashing may be skipped in preview; full hash during job when verify enabled.
- No scheduled backups; manual only.
- No cloud.
