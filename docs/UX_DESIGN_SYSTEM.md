# PathAtlas — UX Design System (v1)

**Status:** Active — governs Step B+ UI work  
**Platform:** macOS 15+, SwiftUI  
**Brand:** Existing `AccentColor` asset and app icon (unchanged this milestone)

## Design intent

PathAtlas should feel like a **coherent premium Mac utility** with iOS-like clarity: generous spacing, readable type, rounded surfaces, and calm color. It is **not** an enterprise admin console.

### Principles

| Principle | Implementation |
|-----------|----------------|
| Plain language | User-facing copy avoids “index”, “manifest”, “token” unless in Advanced |
| Truthful UI | No placeholder metrics; empty states explain the next step |
| Depth without glass noise | Subtle material + single soft shadow on cards; no decorative blur stacks |
| macOS native | `NavigationSplitView`, standard toolbars, keyboard shortcuts, VoiceOver labels |
| Archive-first | Accent and primary actions favor **Backup & Sync** workflows |

---

## Color

### Semantic tokens (`PathAtlasDesign.Semantic`)

| Token | Light | Dark | Use |
|-------|-------|------|-----|
| `surfaceBase` | `windowBackgroundColor` | same | App background |
| `surfaceElevated` | `controlBackground` @ 75% | same | Cards |
| `surfaceSidebar` | window bg | brand gradient | Sidebar |
| `textPrimary` | `.primary` | `.primary` | Headings |
| `textSecondary` | `.secondary` | `.secondary` | Supporting |
| `accent` | `AccentColor` | `AccentColor` | CTAs, progress |
| `statusSuccess` | `.green` | `.green` | Completed |
| `statusWarning` | `.orange` | `.orange` | Reconnect, caution |
| `statusError` | `.red` | `.red` | Failure |
| `strokeSubtle` | primary 8% | primary 12% | Card border |

Legacy `PathAtlasDesign.Colors` remain for Explorer tree; new screens prefer `Semantic`.

---

## Spacing & radius

Unchanged scale (`xxs` 4 → `xxl` 48). **Default card padding:** `md` (16). **Section gap:** `lg` (24). **Dashboard grid minimum column:** 220 pt.

| Radius | Value | Use |
|--------|-------|-----|
| `sm` | 8 | Badges, chips |
| `md` | 12 | Cards (default) |
| `lg` | 16 | Hero panels, drop zones |
| `xl` | 20 | Dashboard storage rings |

---

## Typography

| Style | Font | Use |
|-------|------|-----|
| `heroTitle` | `.largeTitle` rounded semibold | Dashboard welcome |
| `title` | `.title2` rounded semibold | Screen titles |
| `headline` | `.headline` rounded | Card titles |
| `body` | `.body` | Descriptions |
| `caption` | `.caption` | Meta, footnotes |
| `mono` | `.caption` monospaced | Paths (middle truncation) |
| `metric` | `.title` rounded | Large numbers |

**Paths:** `lineLimit(2)`, `truncationMode(.middle)`.

---

## Components

### `PACard`

Rounded card, ultra-thin material, 0.5 pt stroke, light shadow. `prominent: true` for hero metrics.

### `PAMetricCard`

Icon label + large value; used for scan totals and backup summary counts.

### `PAStatusBadge`

Capsule status (neutral, success, warning, error, progress).

### `PAQuickActionCard` (new)

Tappable card with SF Symbol, title, subtitle; used on Dashboard.

### `PAStorageCapacityCard` (new)

Ring or bar chart from **real** `volumeAvailableCapacity` / `volumeTotalCapacity`.

### `PAPrimaryButtonStyle` / `PASecondaryButtonStyle` (new)

Native `Button` styles — filled accent vs bordered secondary.

### `PAEmptyStateView` / `PALoadingRow`

Existing; copy must include a **single** recovery action when possible.

### `PAProgressPanel`

Linear `ProgressView` + optional subtitle (current file path).

---

## Motion

- **Section changes:** none (instant) — macOS convention.
- **Progress:** indeterminate spinner during analyze; determinate when fraction known.
- **Dashboard refresh:** `.animation(.easeInOut(duration: 0.2), value: snapshot)` on metric numbers only.

Avoid gratuitous spring animations on lists with 10k+ rows.

---

## Layout & responsiveness

- `NavigationSplitView` sidebar: 220–280 pt.
- Detail: `minWidth` 640; cards use `LazyVGrid(.adaptive(minimum: 220))`.
- Tables: `minHeight` caps with `ScrollView`; never unbounded vertical growth in fixed windows.
- Inspector: unchanged `WindowLayoutPolicy`.

---

## Icons (SF Symbols)

| Area | Symbol |
|------|--------|
| Home | `house.fill` |
| Backup & Sync | `externaldrive.fill.badge.checkmark` |
| Explorer | `folder.fill` |
| Storage | `chart.pie.fill` |
| History | `clock.arrow.circlepath` |
| Reconnect archive | `cable.connector` |
| Verify | `checkmark.shield` |
| Analyze | `doc.text.magnifyingglass` |

---

## Accessibility

- Every quick action: `accessibilityLabel` + hint.
- Status badges: `accessibilityLabel` equals visible text.
- Storage rings: `accessibilityValue` “72 percent used”.
- Avoid color-only state; pair with icon or text.

---

## Light / dark

- Sidebar dark mode: restrained brand gradient (existing).
- Light mode: flat window background, no gradient sidebar.
- Cards: material works in both; stroke opacity bumps in dark mode.

---

## Copy lexicon

| Avoid | Prefer |
|-------|--------|
| Index build | Analyze / Scan folder |
| Index unavailable | This folder needs to be scanned |
| Manifest | Backup version (Advanced: manifest file) |
| Incremental backup | Archive update |
| SHA-256 verification | Verify file contents (Advanced) |

---

## Related

- [UX_SCREEN_SPECIFICATIONS.md](UX_SCREEN_SPECIFICATIONS.md)
- [UX_INTERACTION_FLOWS.md](UX_INTERACTION_FLOWS.md)