# PathAtlas — Screen Specifications (v1)

Each screen lists **purpose**, **layout**, **data sources** (must be real), and **acceptance criteria**. Step B implements **Home (Dashboard)** fully; other screens use new chrome where noted, existing engines underneath.

---

## 1. Home (Dashboard)

**Purpose:** Landing page; orient user toward archive health and quick actions.

### Layout

```
┌─────────────────────────────────────────────────────────┐
│  Welcome headline                                        │
│  Subtitle (plain language)                               │
├──────────────────────┬──────────────────────────────────┤
│  Mac storage card    │  Archive drive card               │
│  (ring + used/free)  │  (connected / not connected)     │
├──────────────────────┴──────────────────────────────────┤
│  Backup status card (idle / running / last result)       │
├─────────────────────────────────────────────────────────┤
│  Quick actions (3 cards)                                 │
├─────────────────────────────────────────────────────────┤
│  Recent activity (roots analyzed, archive events)        │
└─────────────────────────────────────────────────────────┘
```

### Data sources

| Element | Source |
|---------|--------|
| Mac storage | `URL.homeDirectory` resource values: `volumeTotalCapacity`, `volumeAvailableCapacity` |
| Archive drive | `WorkspaceArchivePreferences.destinationPath` → same volume APIs; if path missing → “Not set up” |
| Disconnected | Path not a directory or volume keys nil → “Not connected” + Reconnect |
| Last archive success | Latest `completedAt` from `BackupCatalog` on archive volume (if readable) |
| Pending changes | Only if source + archive configured: counts from `BackupPlan` after user taps Preview (not auto-faked) |
| Backup status | `BackupStudioModel.phase` |
| Recent activity | Roots with `scanPhase == .completed` (name only); catalog version completions |

### Empty / edge

- No archive: card shows setup CTA → Backup & Sync.
- No roots: activity suggests “Explore Folder” quick action.
- Never show “last backup succeeded” without a catalog entry with `isComplete`.

### Acceptance (Step B)

- [ ] Real Mac volume numbers or honest “unavailable”.
- [ ] Archive card never pretends connected when path invalid.
- [ ] Quick actions navigate to correct sections.
- [ ] Reconnect opens archive folder picker and persists path.

---

## 2. Backup & Sync

**Purpose:** Guided archive workflow (primary product).

### Layout (target; Step B: header + existing engine)

```
Step strip: Source → Archive → Preview → Options → Run
┌─────────────────────────────────────────────────────────┐
│  Source + Archive pickers                                 │
│  Summary row: New | Updated | Unchanged | Preserved      │
│  [ Preview archive update ]  [ Start ]  [ Cancel ]       │
│  ▼ Advanced: verify, exclusions (future), mirror (future) │
│  Progress + result summary                                │
└─────────────────────────────────────────────────────────┘
```

### Data

- `BackupStudioModel`, `BackupService`, `BackupPlanBuilder`.
- Default mode: incremental (archive-preserving).
- Mirror: **not shown** until M5; Advanced section may say “Coming soon” without a button.

### Copy

- Title: **Backup & Sync**; primary button: **Start archive update** (incremental) / **Copy once** when mode selected.

### Acceptance

- [ ] Step B: branded shell + human labels on existing `BackupStudioView`.
- [ ] No destructive controls without confirmation (mirror later).
- [ ] Preview reflects live filesystem walk.

---

## 3. Explorer

**Purpose:** Inventory and navigation for dropped folders.

### Layout

- Empty: large `DropTargetCard` + drag-and-drop.
- Active: tree + table (unchanged split).
- Summary header (progressive): root name, file/folder counts from SQLite, link to Storage / Reports.

### Contextual tools

- Inspector / toolbar: **Understand this folder** (existing Intelligence, optional).
- **Export inventory** → History & Reports or Reports shortcut.
- Deep Scan: optional submenu, not default tab.

### Copy updates

- Replace “Index Unavailable” → “This folder needs to be scanned”.
- “Building file index” → “Analyzing folder…”

### Acceptance (Step C)

- [ ] Drop zone when no roots.
- [ ] AI not primary layout.
- [ ] Export actions reachable.

---

## 4. Storage Manager

**Purpose:** Space analysis dashboard.

### Layout

```
Storage overview metrics (from workspace aggregates)
Largest directories table (from index)
Largest files list
Application bundles section (package kind in index)
Footer note: Cleanup uses Trash — not yet available (no fake delete buttons)
```

### Data

- `WorkspaceAggregateStats`, per-root SQL `largestDirectories`, explorer navigation on row click.

### Acceptance (Step B)

- [ ] Real aggregates only.
- [ ] No enabled delete buttons.
- [ ] “Open in Explorer” works.

---

## 5. History & Reports

**Purpose:** One place for time-related and export workflows.

### Tabs

| Tab | Content |
|-----|---------|
| **Archive versions** | Read `BackupCatalog` when archive path set; link to Backup & Sync restore |
| **Timeline** | Existing `TimelineView` |
| **Compare** | Existing `CompareView` |
| **Reports** | Existing `ReportsView` |

### Banner (persistent)

> **Metadata snapshots** (Timeline) show folder structure history, not recoverable file contents. **Archive versions** store actual files for restore.

### Acceptance (Step B)

- [ ] Hub with working tab switching.
- [ ] Archive tab empty state when no catalog.
- [ ] Distinction banner visible.

---

## Global shell

### Sidebar (5 items)

1. Home  
2. Backup & Sync  
3. Explorer  
4. Storage  
5. History  

Workspace roots section unchanged below.

### Toolbar

- Add folders (global).
- Inspector toggle.

### Window

- `PAContentBackground` + minimum size via existing `WindowSizeClampView`.

---

## Related

- [UX_DESIGN_SYSTEM.md](UX_DESIGN_SYSTEM.md)
- [UX_INTERACTION_FLOWS.md](UX_INTERACTION_FLOWS.md)