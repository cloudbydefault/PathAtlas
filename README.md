# PathAtlas — Explore. Understand. Compare.

**Understand what's inside any folder.**

Native macOS application (Swift/SwiftUI) for local metadata indexing, Explorer navigation, structural intelligence, comparison, timeline snapshots, and reports. **Proprietary source** — this private repository contains the complete application; it is not open source.

| | |
|---|---|
| **Current beta binary** | [v0.8.0-beta.1 prerelease](https://github.com/cloudbydefault/PathAtlas/releases/tag/v0.8.0-beta.1) (authorized testers with repo access) |
| **Beta docs** | [Install](docs/beta/INSTALL.md) · [Privacy](docs/beta/PRIVACY.md) · [Limitations](docs/beta/KNOWN_LIMITATIONS.md) · [Binary license](docs/beta/BINARY_LICENSE.md) |
| **Engineering** | [Release builds](docs/RELEASE.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md) |

Marketing screenshots (fictional demo data): see [`screenshots/README.md`](screenshots/README.md) and [`beta-demo/`](beta-demo/).

## Product overview

PathAtlas helps you make sense of unfamiliar directory trees **on your Mac** without uploading folder contents to the cloud.

| Area | Capability |
|------|------------|
| **Workspace** | Drag-and-drop multiple folders or files; security-scoped bookmarks |
| **Overview** | Dashboard of roots, storage totals, scan status |
| **Explorer** | Tree/table navigation with inspector |
| **File Types** | Extension and storage analytics |
| **Intelligence** | Offline structural analysis; optional Deep Content Scan (explicit) |
| **Apple on-device AI** | Optional Explain / Ask when a compatible system model is available |
| **Compare** | Metadata diffs across indexed scopes |
| **Timeline** | Metadata-only snapshots and snapshot comparison |
| **Reports** | HTML, PDF, Markdown, CSV, JSON exports |

**Requirements (app):** macOS 15+; Apple Intelligence features need supported hardware/software and are opt-in.

## Development

### Requirements

- macOS 15+
- Xcode 16+ (Swift 6)
- `xcodegen` on `PATH`

### Build

```bash
xcodegen generate   # if PathAtlas.xcodeproj is missing
xcodebuild -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  build
```

### Test

```bash
./scripts/run-latest.sh
```

Or:

```bash
xcodebuild test -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=- \
  -only-testing:PathAtlasTests
```

### Run (Debug)

```bash
./scripts/run-app.sh
```

Confirm the running build via **PathAtlas → About PathAtlas**.

### Standalone Release (local)

```bash
./scripts/build-release.sh
./scripts/install-release.sh
./scripts/package-beta-dmg.sh   # beta filename; see docs/RELEASE.md
```

Beta DMG builds are **Apple Development signed**, **not notarized** — see [docs/beta/INSTALL.md](docs/beta/INSTALL.md).

## Feedback

Use [GitHub Issues](https://github.com/cloudbydefault/PathAtlas/issues) (bug/feature templates). Do not attach real private folders—use fictional examples.

## Licensing

- **Source code** in this repository: proprietary; all rights reserved. No OSS license is granted unless explicitly agreed in writing.
- **Beta binaries** from Releases: [docs/beta/BINARY_LICENSE.md](docs/beta/BINARY_LICENSE.md).
