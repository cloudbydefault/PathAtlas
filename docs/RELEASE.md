# PathAtlas release (local RC + GitHub beta)

Standalone macOS builds for personal installation under `~/Applications`. This is **Apple Development** signed for local testing — **not notarized**.

## GitHub prereleases (private repo)

Authorized testers with access to **cloudbydefault/PathAtlas** can download beta DMGs from [Releases](https://github.com/cloudbydefault/PathAtlas/releases).

| Tag | Notes |
|-----|--------|
| `v1.0.0-beta.1` | **Current V1 personal preview** — [release notes](../docs/beta/RELEASE_NOTES_v1.0.0-beta.1.md) |
| `v0.8.0-beta.1` | Legacy layout beta — [release notes](../docs/beta/RELEASE_NOTES_v0.8.0-beta.1.md), [install](../docs/beta/INSTALL.md) (unchanged) |

Upload flow (maintainers): build/package locally, verify checksum, then attach the same DMG + `.sha256` to the GitHub prerelease. Do not rebuild unnecessarily when republishing an existing verified binary.

Expected SHA-256 for `PathAtlas-0.8.0-beta.1-macOS-universal.dmg`:

`39dd13ee2ad0beb9324ded8d1c692ac919aa6b42985afddcceeb38f349ee8d5f`

## Prerequisites

- Xcode 16+ with macOS 15 SDK
- `xcodegen` on `PATH`
- Apple Development certificate in Keychain for **Release** install (`build-release.sh` signs manually after the unsigned Release compile). Override team with `PATHATLAS_DEVELOPMENT_TEAM`. If no development identity is available, set `PATHATLAS_ADHOC_RELEASE=1` for **ad-hoc** personal builds (not notarized, not for redistribution).
- Debug/unit tests use `CODE_SIGNING_ALLOWED=NO` in `run-latest.sh` so tests do not require a “Mac Development” certificate.

## Version

Edit `project.yml`:

- `MARKETING_VERSION` — user-facing version (e.g. `0.8.0`)
- `CURRENT_PROJECT_VERSION` — build number

Release label for filenames: `PATHATLAS_RELEASE_LABEL=rc1` (default in scripts).

## Workflow

```bash
# 1. Full isolated tests (Debug DerivedData — does not touch ~/Applications)
./scripts/run-latest.sh   # optional; or xcodebuild test only

# 2. Release build (isolated DerivedData-Release)
./scripts/build-release.sh

# 3. Install to ~/Applications/PathAtlas.app
./scripts/install-release.sh

# 4. DMG for archive / manual copy (V1 beta filename)
PATHATLAS_RELEASE_LABEL=beta.1 ./scripts/package-v1-beta-dmg.sh
```

Development builds remain:

- `./scripts/run-app.sh` — Debug build, no tests
- `./scripts/run-latest.sh` — Debug build + tests + launch DerivedData app

## What release scripts do

| Script | Purpose |
|--------|---------|
| `build-release.sh` | Icon sync, `xcodegen`, unsigned **Release** `xcodebuild`, ICNS repair, icon verify, manual `codesign --options runtime`, `codesign --verify` |
| `install-release.sh` | Backup existing app, `ditto` install, Launch Services register, launch |
| `package-dmg.sh` | `PathAtlas.app` + Applications alias → `dist/PathAtlas-<ver>-rc1.dmg` + SHA-256 |

**User data** stays in `~/Library/Application Support/PathAtlas/` — install never deletes workspace, indices, intelligence, or snapshots.

## Rollback install

If `install-release.sh` backed up your previous app:

```bash
rm -rf ~/Applications/PathAtlas.app
ditto ~/Applications/PathAtlas.app.backup-YYYYMMDD-HHMMSS ~/Applications/PathAtlas.app
```

## Icon pipeline

1. Source: `PathAtlas/Assets/AppIcon-1024.png` (1024×1024)
2. `sync-app-icon.sh` → `AppIcon.appiconset` + BrandMark
3. Xcode asset catalog + **Compile App Icon ICNS** post-build phase (`compile-app-icon-icns.sh`) — full 10-slot ICNS
4. `verify-app-icon.sh` / `diagnose-app-icon.sh` on the **Release** `.app`

Do not modify bundle resources after signing. If Dock shows a stale icon: quit app, remove from Dock, `killall Dock`, reopen from `~/Applications`.

## Signing check

```bash
codesign --verify --deep --strict --verbose=2 \
  build/DerivedData-Release/Build/Products/Release/PathAtlas.app
codesign -dv --entitlements :- \
  build/DerivedData-Release/Build/Products/Release/PathAtlas.app
```

## Architecture

Release build requests `arm64` and `x86_64` universal binary when dependencies allow. Inspect with:

```bash
lipo -info build/DerivedData-Release/Build/Products/Release/PathAtlas.app/Contents/MacOS/PathAtlas
```

## Manual acceptance (installed Release app)

After install, verify: workspace restore, bookmarks, Explorer, Intelligence, Deep Scan, Compare, Timeline snapshots, Reports export, and icon in Finder/Dock/About.
