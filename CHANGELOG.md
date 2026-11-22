# Changelog

## 1.0.0 — 2025-11-22 (Beta 2)

### Changed
- **Explorer → Export Inventory:** In-app setup sheet, then native Save panel after “Choose save location…”
- **Explorer:** Intelligence / Deep Scan / “Understand This Folder” removed from the product UI; inspector shows metadata only.
- Reports UI no longer offers the Intelligence report type or AI/Deep Scan privacy toggles.
- README home screenshot on GitHub (`screenshots/01-v1-home.png`).

### Fixed
- Explorer Save dialog and export progress for large inventories (streaming CSV/JSON, cancel, completion feedback).
- Large export startup: no duplicate recursive subtree counts; depth-first index streaming.
- Inspector no longer shows perpetual “Analyzing…” after index complete.

### Notes
- Manual validation: ~148k-file PythonBench inventory export (CSV + JSON).
- **`v1.0.0-beta.1`** prerelease unchanged.

## 1.0.0 — 2025-11-22 (Beta 1)

### Added
- **V1 product redesign** — Home, Backup & Sync, Explorer, Storage, and History & Reports primary navigation ([docs/PRODUCT_VISION_V1.md](docs/PRODUCT_VISION_V1.md)).
- **Backup Studio** workflows integrated in Backup & Sync — preview, copy once, archive-preserving incremental versions, verification, restore ([docs/BACKUP_STUDIO.md](docs/BACKUP_STUDIO.md)).
- Standard macOS user folder discovery; My Folders sections; streaming complete inventory export; redesigned Explorer and Storage manager UIs.
- New application icon pipeline and runtime Dock registration ([docs/RELEASE.md](docs/RELEASE.md)).
- Private GitHub prerelease **`v1.0.0-beta.1`** with universal DMG ([docs/beta/RELEASE_NOTES_v1.0.0-beta.1.md](docs/beta/RELEASE_NOTES_v1.0.0-beta.1.md)).

### Notes
- Personal preview — external-drive backup/restore acceptance not fully verified on real volumes ([docs/V1_EXTERNAL_ARCHIVE_UAT.md](docs/V1_EXTERNAL_ARCHIVE_UAT.md)).
- **`v0.8.0-beta.1`** prerelease, tag, and DMG remain unchanged for users who need the legacy layout.

## 0.9.0 — development (merged to `main`)

### Added
- Backup Studio domain and services (incremental archive metadata, manifests, restore).
- Large automated test expansion (backup, storage, explorer UX, streaming export).

### Notes
- Development track only; superseded by **1.0.0 Beta 1** on `main`.

## 0.8.0 — 2025-10-23 (Beta 1)

### Added
- First **private** GitHub prerelease `v0.8.0-beta.1` with universal macOS DMG (see [docs/beta/RELEASE_NOTES_v0.8.0-beta.1.md](docs/beta/RELEASE_NOTES_v0.8.0-beta.1.md)).
- Beta documentation under `docs/beta/`, issue templates, screenshot capture workflow in-repo.

### Changed
- Consolidated former public showcase content into this repository; retired separate beta repository after migration.

## 0.8.0 — 2025-10-15 (Release Candidate 1)

### Added
- Standalone Release build, install, and DMG packaging scripts (`build-release.sh`, `install-release.sh`, `package-dmg.sh`).
- Apple Development signing, hardened runtime, isolated `DerivedData-Release`, and `docs/RELEASE.md`.

## 0.7.0 — 2025-10-15

### Added
- **Reports** — export indexed metadata as HTML, PDF, Markdown, CSV, and JSON without rescanning or cloud upload.
- Report types: Folder Overview, Detailed Inventory, Intelligence (cached Structural Intelligence / Deep Scan / optional session AI), Comparison, and Timeline (snapshot diffs).
- Reports UI: type/format selection, section toggles, privacy controls, live preview, progress, cancellation, and native save panel.
- Isolated `ReportExportTests` validating HTML escaping, CSV formula injection, JSON schema, PDF bytes, and fixture file output.

## 0.6.1 — 2025-10-14

### Added
- **Structure Timeline** — metadata-only index snapshots per root via SQLite backup, retention, and snapshot-vs-snapshot comparison.
- Timeline UI with scan history, manual **Save Snapshot**, auto-snapshot after user-initiated rescans when history is enabled.
- Live-index navigation hints for historical comparison rows (current index vs metadata-only).

## 0.6.0 — 2025-10-14

### Added
- **Compare Folders** — diff two indexed directory scopes (across roots) using SQLite metadata only.
- `DirectoryComparisonService` with relative-path matching, summary metrics, cancellable runs, and index-token cache invalidation.
- Compare UI: dual source pickers, filters (All / Only A / Only B / Changed / Matching), search, sort, pagination, Explorer and Finder actions.

## 0.5.1 — 2025-10-14

### Fixed
- On-device AI context overflow on large Deep Scan folders (100+ documents) by token-aware evidence sampling, profile tiers, and one bounded retry with a fresh `LanguageModelSession`.
- AI packaging no longer forwards merged Deep Scan fact dumps into prompts.

### Changed
- Separate Explain vs Ask generation state, preparing/generating/failed UI, and sampling disclosure when evidence is representative.

## 0.5.0 — 2025-10-14

### Added
- On-device **Explain with AI** and **Ask PathAtlas** using `FoundationModels` / `SystemLanguageModel.default` (macOS 26+, weak-linked).
- Evidence package builder, structured `@Generable` responses, and validation of evidence IDs before navigation.
- Mock AI provider for deterministic unit tests.

### Improved
- Deep Scan cache freshness checks (index token, size, modification date).
- Explicit Deep Scan completion status (complete / partial / cancelled / failed).

## 0.4.0 — 2025-10-14

### Added
- **Deep Scan** — explicit opt-in local content extraction with progress, cancellation, and privacy summary.
- `ContentExtractionService` with PDFKit, plain text, JSON/YAML/TOML/XML/plist, Python/Node/Swift/PowerShell extractors.
- Optional Vision OCR for images (disabled by default).
- Deep Scan cache (snippets and summaries only), merge with Quick Scan via `IntelligenceEnrichment`.
- Deep Scan UI in Intelligence view and clear-results action.

### Unchanged
- Quick Scan remains the default; no automatic Deep Scan on add/root scan.
- AI Explanation reserved for v0.5.

## 0.3.0 — 2025-10-14

### Added
- **Structural Folder Intelligence** — offline, rule-based analysis of indexed folders using SQLite metadata (extensions, layout, manifest filenames).
- Intelligence sidebar with explanations, verified facts, category scores, extension highlights, and navigable evidence.
- Inspector **Understanding** section for selected folders.
- Analysis cache keyed by root, node, and index build token; invalidates on rescan.
- `FolderIntelligenceTests` fixtures and `index_build_token` meta for cache invalidation.

## 0.2.3 — 2025-10-14

### Fixed
- Test host and smoke tests writing `PathAtlasExplorerSmoke-*` roots into real `~/Library/Application Support/PathAtlas` — tests now use isolated storage (`PathAtlasStoragePaths`).
- Explorer infinite “Building file index…” for missing/invalid bookmarks — terminal error UI with reconnect, remove, and switch-root actions.
- Explorer sidebar crash (`NSGenericException` constraint update during layout) caused by outline document sizing in `NSSplitView`/outline layout feedback loops.
- Window growing past the screen when navigating Explorer/Overview (unbounded table/outline widths, ScrollView `GeometryReader` bars, excessive scene min width).
- Explorer folder tree phantom grey rows (outline document height matched to row content via `ExplorerOutlineScrollView`).
- Long filenames/paths truncating with tooltips instead of expanding layout.
- Dock/Finder blank icon caused by `NSApp.applicationIconImage` override from a generic `NSWorkspace` placeholder — removed runtime override; use bundled `AppIcon.icns` only.

### Added
- `WindowLayoutPolicy`, `WindowSizeClampView`, and layout regression tests.
- Inspector auto-collapse only when shrinking below a width threshold.

## 0.2.2 — 2025-10-14

### Added
- Design system tokens, sidebar branding (logo, tagline, Workspace roots), and shared card/metric components.
- Explorer split browser: folder tree + metadata table with integrated toolbar/breadcrumbs.
- Inspector header, segmented Details/Distribution pane, and polished action grouping.
- `scripts/sync-app-icon.sh`, `scripts/verify-app-icon.sh`, and icon verification integrated into `run-latest.sh`.
- Runtime `AppIconRegistration` so Dock/app switcher resolve the bundle icon when launching the `.app`.
- `docs/APP_ICON.md` — end-to-end icon pipeline and Dock cache recovery.

### Changed
- Overview and File Types use premium cards, materials, and consistent content backgrounds.
- Main window sidebar width and section navigation layout refined.

## 0.2.1 (patch 3) — 2025-10-14

### Fixed
- `run-latest.sh` no longer launches PathAtlas as a background shell job (SIGHUP on script exit). Uses `open -n` so the app stays running after Terminal returns.
- Removed killing the app on inconclusive/failed Accessibility window-title checks.

### Added
- Debug launch log at `~/Library/Application Support/PathAtlas/last-launch.log` for script verification of build identifier and bundle path.

## 0.2.1 (patch 2) — 2025-10-11

### Fixed
- Main window title no longer shows "Inspector" when Overview is selected (inspector `.navigationTitle` removed; section title on detail `NavigationStack` only).

### Added
- About PathAtlas sheet with version, build number, and auto-generated build identifier (git commit + UTC timestamp).
- `scripts/run-latest.sh` — build, test, launch exact DerivedData binary, and verify runtime build line.

## 0.2.1 — 2025-10-11

### Fixed
- Explorer outline expansion/selection (removed selection-triggered full reloads; stable outline item identity).
- Shared navigation targets with pending reveal, back/forward history, and persisted explorer selection.
- Overview and File Types deep linking into Explorer by indexed node ID.
- Main window title vs inspector panel title; Copy Path in inspector and commands.
- Custom AppIcon asset catalog integration.

## 0.2.0 — 2025-10-11

### Added
- Persistent per-root SQLite file indexes for queryable navigation without rescanning.
- Explorer with lazy NSOutlineView tree, search, sort, breadcrumbs, Reveal in Finder and Quick Look.
- Overview dashboard with deduplicated workspace totals, root breakdown, extension chart and largest folders.
- File Types view with per-root or deduplicated workspace scope and drill-down to Explorer.
- Overlap-aware workspace aggregation to avoid double-counting nested roots.

## 0.1.0 — 2025-10-11

### Added
- Native SwiftUI macOS application shell with NavigationSplitView sidebar and inspector.
- Design tokens and reusable UI components (empty states, cards, status badges).
- Multi-root workspace with security-scoped bookmark persistence.
- Drag-and-drop and Open Panel import for folders and files.
- Background metadata inventory scanner with cancellation and error reporting.
- Overview root list with availability and scan state.
- Unit tests for path utilities, overlap detection, and workspace persistence.
