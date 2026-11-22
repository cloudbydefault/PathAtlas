# PathAtlas — Back up. Explore. Reclaim space.

PathAtlas is a native macOS SwiftUI utility for **archive-preserving incremental backup**, folder exploration and storage cleanup. It does not upload your data to the cloud for its core workflows.

> **Release status:** The latest **V1** personal preview is [**v1.0.0-beta.1**](https://github.com/cloudbydefault/PathAtlas/releases/tag/v1.0.0-beta.1) (redesigned Home, Backup & Sync, Explorer, Storage, History). The earlier [**v0.8.0-beta.1**](https://github.com/cloudbydefault/PathAtlas/releases/tag/v0.8.0-beta.1) build (legacy navigation) remains available for comparison — it was **not** replaced or removed. This repository is private and proprietary.

## What V1 does

| Area | Capability |
|---|---|
| **Home** | Mac capacity, saved archive profiles, shortcuts to standard folders. |
| **Backup & Sync** | Preview, copy once, archive-preserving incremental versions, SHA-256 verification and restore. Destination capacity is not hardcoded. |
| **Explorer** | Index folders, browse paths, understand unfamiliar projects, export complete CSV/JSON inventories and copy summaries. |
| **Storage** | Review indexed large items and applications; inspect them and use confirmed Trash cleanup where supported. |
| **History** | Browse backup versions, restore selected files, compare folders, review metadata-only timeline snapshots and generate reports. |

Archive Update is **not a mirror**: removing a file from the Mac does not automatically delete its archived history. Structure Timeline stores metadata only and cannot restore file contents. No scan, copy, restore, or deletion runs automatically just because you open the app.

Standard Mac folders (Desktop, Documents, Downloads, Pictures, Movies and Music) are discovered, but must be explicitly analyzed or selected for backup.

## Screenshots

![PathAtlas V1 — Home dashboard with My Folders and quick actions](screenshots/01-v1-home.png)

Approved V1 Home screenshot (fictional demo workspace only — no personal paths or file inventories).

## Requirements & local development

macOS 15+, Xcode 16+, Swift 6, xcodegen. **Intelligence / on-device AI folder analysis has been removed** from the Explorer product surface (next beta); indexing, export, backup, and reports remain.

~~~bash
cd PathAtlas
./scripts/run-app.sh
~~~

Run isolated unit tests without a development certificate:

~~~bash
xcodegen generate
xcodebuild -scheme PathAtlas -project PathAtlas.xcodeproj \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=- \
  -only-testing:PathAtlasTests test
~~~

Before publishing V1: [real-drive backup/restore UAT](docs/V1_EXTERNAL_ARCHIVE_UAT.md). Unit tests do not prove external-volume reliability.

## Downloads

| Release | Layout | Install / notes |
|---------|--------|-----------------|
| [**v1.0.0-beta.1**](https://github.com/cloudbydefault/PathAtlas/releases/tag/v1.0.0-beta.1) | V1 redesign | [Release notes](docs/beta/RELEASE_NOTES_v1.0.0-beta.1.md) · Apple Development signed, **not notarized** |
| [v0.8.0-beta.1](https://github.com/cloudbydefault/PathAtlas/releases/tag/v0.8.0-beta.1) | Legacy beta | [Install](docs/beta/INSTALL.md) |

## Links
- [Product vision](docs/PRODUCT_VISION_V1.md) · [Backup Studio](docs/BACKUP_STUDIO.md) · [Release engineering](docs/RELEASE.md)
- [V1 UAT](docs/V1_EXTERNAL_ARCHIVE_UAT.md) · [Screenshots & release checklist](docs/V1_SCREENSHOT_RELEASE_CHECKLIST.md) · [Tracking issue](https://github.com/cloudbydefault/PathAtlas/issues/1)

**Privacy & licensing:** exported file inventories can contain sensitive names. Review before sharing. Source code is proprietary, all rights reserved; see [binary license](docs/beta/BINARY_LICENSE.md).
