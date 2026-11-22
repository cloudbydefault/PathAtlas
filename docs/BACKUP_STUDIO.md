# Backup Studio (v0.9.0)

Backup Studio extends PathAtlas with **non-destructive** copy, versioned incremental backup, and restore.

## Operations

| Mode | Purpose |
|------|---------|
| **Copy Once** | Full one-time copy into a folder you choose |
| **Incremental Backup** | Versioned history under `{destination}/.pathatlas-backup-studio/` |
| **Restore** | Recover a completed version into a new subfolder |

Sources are **never modified or deleted** by backup jobs.

## Verification

Optional **SHA-256** compares source and destination **content**. Metadata-only checks are not reported as verification.

## Incomplete backups

If a job fails or is cancelled, the version remains **incomplete** (`manifest.isComplete == false`) and cannot be restored until a successful run completes. Resume journal data is stored beside the version (`journal.json`).

## Storage

Incremental payload files live under each version’s `payload/` directory. Unchanged files in later versions reference earlier versions via manifest `contentRef` (no hard links).

## Known limitations

- Extended attributes/resource forks: best-effort via `FileManager`; some network volumes may not preserve all metadata.
- Very large trees: verification time grows with SHA-256 enabled.
- No automatic scheduled backups in v0.9.

## Manual acceptance (Phase 11)

Use an isolated temp directory (not production Application Support). See `BackupStudioTests.testIncrementalTwoVersionsManualScenario` for the canonical layout (`common.txt`, `changed.txt`, `only-original.txt`, `Subfolder/document.md`).
