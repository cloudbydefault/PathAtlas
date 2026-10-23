# PathAtlas 0.8.0 Beta 1 — First Preview

Thank you for testing PathAtlas. This is a **prerelease** binary; expect rough edges and future breaking changes.

**Repository:** [cloudbydefault/PathAtlas](https://github.com/cloudbydefault/PathAtlas) (private — authorized testers only)

## What’s included

- Multi-root workspace with drag-and-drop import and local metadata indexing
- Overview dashboard, Explorer, and File Types analytics
- Structural Intelligence (offline) and optional Deep Content Scan
- Optional Apple on-device AI explanations and Q&A **when your Mac and OS support an available on-device model**
- Compare folders using indexed metadata
- Structure Timeline with metadata snapshots and snapshot comparison
- Reports: HTML, PDF, Markdown, CSV, and JSON

## System requirements

- **macOS 15 (Sequoia) or later** for core features
- Apple on-device AI requires compatible hardware/software (opt-in)

## Install

See [INSTALL.md](INSTALL.md).

1. Download `PathAtlas-0.8.0-beta.1-macOS-universal.dmg` from this repository’s **Releases** page
2. Verify SHA-256 with the `.sha256` file in the same release
3. Drag PathAtlas to Applications and launch from there

## Signing and Gatekeeper

This build is signed with an **Apple Development** certificate for early testing. It is **not notarized**. macOS may require **Privacy & Security → Open Anyway** on first launch. Do not disable Gatekeeper globally.

## Privacy

- Local-first indexing; no cloud upload of your folder contents for core features
- Deep Scan and AI are **opt-in**
- Timeline snapshots store **metadata only**
- Compare uses metadata; matching fields do **not** prove byte-identical files

Details: [PRIVACY.md](PRIVACY.md)

## Known limitations

[KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md)

## Feedback

[Open an issue](https://github.com/cloudbydefault/PathAtlas/issues) — use fictional examples; do not attach private folders.

## Checksum

```bash
shasum -a 256 -c PathAtlas-0.8.0-beta.1-macOS-universal.dmg.sha256
```

Expected: `39dd13ee2ad0beb9324ded8d1c692ac919aa6b42985afddcceeb38f349ee8d5f`

Binary distribution terms: [BINARY_LICENSE.md](BINARY_LICENSE.md). Source code in this repository is proprietary and not licensed for redistribution.
