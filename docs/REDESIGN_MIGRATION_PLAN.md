# PathAtlas — Redesign Migration Plan

**Status:** Proposed sequential milestones — **for review before implementation**  
**Constraints:** No git history rewrite; no v0.8.0 tag/release changes; no production Application Support deletion; no large UI rewrite in audit phase  
**Working branch strategy:** Continue on `feature/backup-studio-v0.9` or cut `feature/product-redesign-v1` from it (merge backup work first)  
**Date:** 2026-03-21

---

## Migration goals

1. Ship **product clarity** (archive-first) without breaking v0.8.0 users.
2. Keep `.pathatlas-backup-studio/` catalogs **readable** by v0.9 and v1 app builds.
3. Preserve `workspace.json` root records and SQLite indices.
4. Each milestone **builds and tests**; no dangling UI.

---

## Backward compatibility

| Asset | Location | Compatibility plan |
|-------|----------|-------------------|
| Workspace roots | `~/Library/Application Support/PathAtlas/workspace.json` | Schema additive only; new optional `archiveJobRefs` |
| SQLite indices | `…/indices/{uuid}.sqlite` | Unchanged |
| Index snapshots | `…/snapshots/{uuid}/` | Unchanged |
| Backup catalog | `{dest}/.pathatlas-backup-studio/catalog.json` | `schemaVersion` bump; v1 reads v1; unknown fields ignored |
| v0.8.0-beta.1 tag on `main` | GitHub | Frozen; redesign merges via PR when ready |

**No automatic migration** of user files on disk except optional JSON fields written on first launch of new build after user confirms.

---

## Testing strategy (disposable data only)

| Layer | Approach |
|-------|----------|
| Unit / integration | Temp dirs; `PATHATLAS_STORAGE_ROOT`; never `Application Support` |
| Backup / archive | Extend `BackupStudioTests` → `ArchiveJobTests` |
| Mirror mode | Synthetic trees; assert **zero** destination deletes in default incremental |
| Cleanup | Trash to temp volume or mock `FileManager` wrapper |
| UITests | Smoke navigation only; no production paths |
| Manual UAT | Isolated 4 TB HDD or disk image; Phase 11 layout from [BACKUP_STUDIO.md](BACKUP_STUDIO.md) |

**Regression gate per milestone:** `xcodebuild test` with `CODE_SIGNING_ALLOWED=NO`; Backup + storage isolation suites green.

---

## Implementation milestones

Milestones are **sequential** and individually shippable on the feature branch.

### M0 — Documentation and navigation map

- [x] `PRODUCT_VISION_V1.md`
- [x] `REDESIGN_ARCHITECTURE.md`
- [x] `REDESIGN_MIGRATION_PLAN.md`

---

### UX-F — Visual foundation (Step A + B) **in progress**

**Goal:** Cohesive design system + five-pillar shell + real-data Home dashboard.

| Deliverable | Detail |
|-------------|--------|
| Step A docs | `UX_DESIGN_SYSTEM.md`, `UX_SCREEN_SPECIFICATIONS.md`, `UX_INTERACTION_FLOWS.md` |
| Design tokens | Semantic colors, button styles, quick actions, storage capacity card |
| Navigation | `AppSection` → Home, Backup & Sync, Explorer, Storage, History & Reports |
| Home | `DashboardHomeView` — Mac + archive volumes, quick actions, activity |
| Wrappers | `BackupSyncView`, `StorageManagerView`, `HistoryReportsHubView` |
| Persistence | Additive `archivePreferences` in `workspace.json` |
| Intelligence / File Types | Inspector + Storage/History; not primary sidebar |

**Acceptance criteria**

- Light and dark: cards readable; no clipped primary controls at min window width.
- No fake metrics; archive disconnected state is calm with Reconnect.
- Archive Update quick action routes to Backup & Sync.
- `ExplorerSectionSmokeTests` + `BackupStudioTests` pass.
- UI smoke: sidebar label **Home** (replaces Overview).

**Out of scope for UX-F:** Full Backup wizard redesign, Storage cleanup, Mirror mode, Explorer summary header (Step C).

---

### M1 — Information architecture (folded into UX-F)

| Task | Status |
|------|--------|
| Five-pillar sidebar | UX-F |
| Map engines to sections | UX-F |
| Hide Intelligence from sidebar | UX-F |

---

### UX-C — Progressive screen polish (Step C)

Sequential UI pass per [UX_SCREEN_SPECIFICATIONS.md](UX_SCREEN_SPECIFICATIONS.md):

1. Home refinements (pending preview banner)
2. Backup & Sync guided steps + Advanced drawer
3. Explorer drop zone + summary strip + export shortcuts
4. Storage charts + bundle section
5. History hub polish + archive restore deep links

---

### M2 — Archive job persistence

**Goal:** Independent jobs per source → archive destination.

| Task | Detail |
|------|--------|
| `ArchiveJob` model + `jobs/{id}.json` under studio root | Source key, bookmarks reference, policy default `.preservingIncremental` |
| `ArchiveJobStore` | Load/save alongside `BackupManifestStore` |
| Dashboard read model | Last run, incomplete journal detection via existing `findResumableVersion` |
| UI | List jobs in Backup & Sync; create/edit job |

**Reuse:** `BackupService`, catalog `sourceKey`, `BackupPathSafety`.

**Tests:** Job round-trip; two jobs same archive volume; corrupt job JSON rejected.

---

### M3 — Scoped access and archive home

**Goal:** Reliable external drive I/O.

| Task | Detail |
|------|--------|
| `ScopedAccessSession` | Hold source + archive URLs for job |
| `archive-home.json` | Persist archive volume bookmark |
| Reconnect UX on Dashboard | Stale bookmark messaging |
| Integrate with `BackupService` run entry points | |

**Tests:** Simulated resolve failure; ensure stopAccess in defer.

**Risk:** Medium — real hardware UAT required.

---

### M4 — Operation logs and dry-run

**Goal:** Robocopy-like transparency.

| Task | Detail |
|------|--------|
| `operations.log.jsonl` per version | timestamp, path, action, status |
| Dry-run mode | Run plan builder only; no payload writes; log would-copy |
| UI log viewer | Filter errors |

**Tests:** Dry-run leaves no payload mutation; log line count matches plan.

---

### M5 — Mirror mode (advanced)

**Goal:** Destructive sync as **opt-in** only.

| Task | Detail |
|------|--------|
| `BackupPlanBuilder` extension | `deletionsOnDestination` when policy == mirror |
| `MirrorExecutor` | Delete only listed paths; never source |
| Confirmation sheet | Must match preview hash/count |
| Catalog policy gate | Refuse mirror without `userConfirmedMirrorAt` |

**Tests:** Default incremental never deletes archive files; mirror deletes only preview set; cancel mid-mirror.

**Risk:** **High** — integrity; extensive review.

---

### M6 — Storage Manager v1

**Goal:** Actionable cleanup path.

| Task | Detail |
|--------|--------|
| `StorageManagerView` | Largest files/folders from index |
| `StorageCleanupService` | Trash with confirmation |
| Block cleanup during active archive job on overlapping paths | |

**Tests:** Trash moves to `.Trash` on temp volume; no `removeItem` permanent delete.

---

### M7 — Onboarding

**Goal:** Mac home-folder permission flow.

| Task | Detail |
|------|--------|
| First-run sheet | Explain archive + explorer; pick folders |
| Optional archive volume setup | |
| Skip path for existing v0.8 users | Detect existing `workspace.json` roots |

**Tests:** Onboarding state machine; no writes until user confirms.

---

### M8 — History & Reports consolidation

**Goal:** Single History area.

| Task | Detail |
|------|--------|
| Sub-tabs: Reports, Index timeline, Compare, **Archive versions** | |
| Archive versions UI | Reuse restore list from `BackupStudioView` |
| Cross-links | “Compare index” vs “Restore file content” help text |

**Tests:** Report export unchanged; navigation smoke.

---

### M9 — Optional rsync backend (spike)

**Goal:** Evaluate only if Swift engine insufficient for xattr-heavy trees.

| Task | Detail |
|------|--------|
| Feature flag `PATHATLAS_USE_RSYNC` | Developer builds only |
| Wrapper with same plan preview | Deletions still via mirror policy UI |
| Document App Store incompatibility | |

**Gate:** Spike may be **cancelled** if Swift engine meets UAT.

---

### M10 — Hardening and docs

**Goal:** Release candidate on branch (not GitHub release without approval).

| Task | Detail |
|------|--------|
| Expand tests: symlinks, dest-in-source, disconnect | |
| Update `IMPLEMENTATION_STATUS.md`, user docs | |
| Performance notes: 1 TB source / 4 TB archive | |
| Manual acceptance checklist | |

---

## Suggested timeline (engineering order)

```text
M0 (docs) → M1 (nav) → M2 (jobs) → M3 (bookmarks) → M4 (logs/dry-run)
    → M5 (mirror) → M6 (storage) → M7 (onboarding) → M8 (history UI) → M9 (optional) → M10
```

Parallelization after M3: M6 Storage can proceed while M5 mirror is in review (separate modules).

---

## Branch and release policy

| Action | Policy |
|--------|--------|
| Merge to `main` | Only after milestone set agreed + tests green |
| Tag `v0.9.0` / public release | **User approval**; v0.8.0-beta.1 remains |
| Production Application Support | Never deleted or reset by app or tests |
| GitHub release | Not created during redesign unless requested |

---

## Open decisions (for stakeholder review)

1. **Rename** `.pathatlas-backup-studio` directory for branding, or keep for compatibility?
2. **Intelligence** — hide completely or keep under History / Inspector?
3. **Mirror** — allow only within Archive Library tree, or any user-picked folder?
4. **App Store** — target Developer ID only for v1, or plan sandbox now?
5. **Default onboarding paths** — suggest `Documents`, `Desktop`, game library paths, or user-only pick list?

---

## Definition of done (redesign v1)

- [ ] User can configure **multiple archive jobs** from Mac sources to one 4 TB volume.
- [ ] Default runs are **archive-preserving**; mirror requires explicit deletion preview.
- [ ] Restore recovers **file content** from historical versions.
- [ ] Explorer + exports support troubleshooting workflows.
- [ ] Storage Manager trashes items with confirmation.
- [ ] v0.8 workspace and v0.9 backup catalogs still load.
- [ ] All automated tests use disposable storage; manual UAT documented.

---

## Related documents

- [PRODUCT_VISION_V1.md](PRODUCT_VISION_V1.md)
- [REDESIGN_ARCHITECTURE.md](REDESIGN_ARCHITECTURE.md)