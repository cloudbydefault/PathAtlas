# PathAtlas Implementation Status

## v0.9.0 (development — `feature/backup-studio-v0.9`)

| Area | Status |
|------|--------|
| UX blueprint (`docs/UX_*.md`) + migration UX-F | Done |
| Five-pillar shell (Home, Backup & Sync, Explorer, Storage, History) | Done |
| Home dashboard (profiles, preview bridge, real volumes) | Done |
| Backup & Sync UX-C wizard (profiles, volume trust, capacity) | Done |
| Backup Studio engine (Copy Once / Incremental / Restore) | Done (unchanged on-disk format) |
| `BackupCopyEngine`, path safety, atomic partial writes | Done |
| Incremental manifests + catalog under `.pathatlas-backup-studio/` | Done |
| SHA-256 optional verification | Done |
| Resume journal + auto-resume on Start | Done |
| `BackupRestoreService` + restore history UI | Done |
| `BackupStudioTests` (isolated temp dirs) | Done |
| Security-scoped bookmarks during long jobs | Partial — panel access only |
| Extended attributes / resource forks | Best-effort; limitations documented |
| Manual Phase 11 UAT on your machine | Pending |
| GitHub release / tag for v0.9.0 | **Not published** (per guardrails) |

## v0.8.0 (published beta)

| Area | Status |
|------|--------|
| GitHub prerelease `v0.8.0-beta.1` | Published |
| Reports, Timeline, Compare (v0.6–0.7 stack) | Done |

## v0.6.1

| Area | Status |
|------|--------|
| Index snapshots (SQLite backup, manifest, retention) | Done |
| Timeline UI + snapshot comparison (reuses diff engine) | Done |
| Auto-snapshot on user rescan when history enabled | Done |
| `IndexSnapshotTests` + production storage isolation | Done |
| User UAT (Version-A timeline workflow) | **Pending your confirmation** |

## v0.6.0

| Area | Status |
|------|--------|
| Directory comparison engine (SQLite metadata, relative paths) | Done |
| Compare UI (filters, pagination, A/B stats, Explorer/Finder) | Done |
| Comparison cache + invalidation on rescan | Done |
| `DirectoryComparisonTests` incl. 10k perf fixture | Done |

## v0.5.1

| Area | Status |
|------|--------|
| Token-aware evidence packaging (profiles, sampling, diagnostics) | Done |
| Context overflow detection + one bounded retry (fresh session) | Done |
| Separate Explain / Ask UI phases + sampling disclosure | Done |
| `FolderAIContextBudgetTests` + opt-in `FoundationModelsLiveTests` | Done |

## v0.5.0

| Area | Status |
|------|--------|
| Explain with AI + Ask PathAtlas (on-device `SystemLanguageModel`) | Done |
| Evidence package + `@Generable` structured output + ID validation | Done |
| Mock AI provider for unit tests | Done |
| Deep Scan freshness (size/date/token) | Done |
| Private Cloud Compute / cloud fallback | Not used |

## v0.4.0

| Area | Status |
|------|--------|
| Quick Scan (metadata-only default) | Done |
| Deep Scan (opt-in, local extractors, limits, cancel) | Done |
| PDF / text / JSON / YAML / TOML / XML / plist extractors | Done |
| Python / Node / Swift / PowerShell manifest extractors | Done |
| Optional Vision OCR (off by default) | Done |
| Deep Scan cache (snippets, not full documents) | Done |

## v0.3.0

| Area | Status |
|------|--------|
| Structural folder intelligence (rule-based, SQLite metadata) | Done |
| Intelligence sidebar + inspector Understanding | Done |
| Analysis cache + index build token invalidation | Done |
| Evidence navigation → Explorer | Done |

## v0.2.3

| Area | Status |
|------|--------|
| Responsive window / split layout | Done |
| Explorer outline document sizing | Done |
| Runtime icon override removed | Done |
| Test storage isolation + production checksum scripts | Done |

## v0.2.2

| Area | Status |
|------|--------|
| App icon pipeline (catalog → icns, verify scripts) | Done |
| Branded sidebar + design tokens | Done |
| Explorer tree + metadata table split | Done |
| Overview / File Types visual polish | Done |
| Inspector tabs (Details / Distribution) | Done |
| Intelligence / Foundation Models | Rule-based v0.3; FM planned later |
| Compare | Done (v0.6) |
| Reports export | Planned |

## v0.2.x (retained)

| Area | Status |
|------|--------|
| Persistent SQLite index | Done |
| Explorer (lazy tree) | Done |
| Overview dashboard | Done |
| File Types | Done |
| Search / sort / breadcrumbs | Done |
| Reveal in Finder / Quick Look | Done |
| Overlap-aware totals | Done |
| Overview → Explorer deep linking | Done |
| `run-latest.sh` detached launch | Done |

## v0.1 (retained)

| Area | Status |
|------|--------|
| Workspace roots & bookmarks | Done |
| Drag-and-drop / Open Panel | Done |
| Scan progress & cancellation | Done |
| Root list & inspector | Done |
