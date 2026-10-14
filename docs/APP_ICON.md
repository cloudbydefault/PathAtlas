# PathAtlas app icon pipeline

PathAtlas ships its icon through the **asset catalog**, not a hand-placed `.icns` in source control alone.

## Source assets

- Master (not inside the appiconset folder): `PathAtlas/Assets/AppIcon-1024.png`
- Regenerate all slots: `./scripts/sync-app-icon.sh`
- Sidebar brand mark: `BrandMark.imageset` (also updated by the sync script)

## Xcode / build settings (`project.yml`)

| Setting | Value |
|---------|--------|
| `ASSETCATALOG_COMPILER_APPICON_NAME` | `AppIcon` |
| `INFOPLIST_KEY_CFBundleIconName` | `AppIcon` |
| `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS` | `YES` |

Xcode compiles the catalog into:

- `PathAtlas.app/Contents/Resources/AppIcon.icns`
- `PathAtlas.app/Contents/Resources/Assets.car`

## Launch correctly

Always run the **application bundle**, not the Mach-O executable directly:

```bash
open -n build/DerivedData/Build/Products/Debug/PathAtlas.app
```

`scripts/run-latest.sh` uses `open -n` for this reason. Launching `Contents/MacOS/PathAtlas` bypasses Launch Services and often shows a generic icon in the Dock.

Do **not** set `NSApp.applicationIconImage` from `NSWorkspace.shared.icon(forFile:)` for DerivedData or freshly built bundles — Launch Services may still return a generic placeholder and that override replaces the correct compiled icon in the Dock. PathAtlas relies on the bundled `AppIcon.icns` / asset catalog only.

## Verify after build

```bash
./scripts/verify-app-icon.sh build/DerivedData/Build/Products/Debug/PathAtlas.app
```

Checks:

- Source PNG slots present
- `CFBundleIconName` == `AppIcon`
- `AppIcon.icns` in the bundle
- Optional `iconutil` decode and `NSWorkspace` icon resolution (requires GUI session)

## Bundle correct but Dock still wrong?

macOS caches Dock icons separately from the on-disk `.app`.

1. Quit PathAtlas.
2. Remove PathAtlas from the Dock if it was pinned.
3. Run: `killall Dock`
4. Launch again: `open -n /path/to/PathAtlas.app`

Finder should show the custom icon when the bundle is correct; if Finder is correct but Dock is not, the steps above are the minimal fix—not a project misconfiguration.
