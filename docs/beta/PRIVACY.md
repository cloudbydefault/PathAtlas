# PathAtlas privacy summary (beta)

PathAtlas is designed as a **local-first** macOS application. This document describes how data is handled in **0.8.0 Beta 1**. It is not legal advice.

## What stays on your Mac

- Workspace configuration (roots you add, display names, security-scoped bookmarks).
- SQLite index databases derived from **file and folder metadata** (names, paths, sizes, dates, types).
- Optional **Deep Scan** caches (short text snippets and summaries you explicitly requested).
- Optional **Structural Intelligence** and comparison caches derived from metadata.
- **Timeline snapshots** containing **metadata only**—not full file contents.
- Exported reports you save to locations you choose.

PathAtlas does **not** operate a cloud backend for indexing your folders in this beta.

## What PathAtlas reads

| Feature | Data accessed |
|---------|----------------|
| Quick index / Explorer | Metadata via standard file APIs |
| Deep Scan (opt-in) | File contents for supported types, on device |
| Compare / Timeline | Metadata from local indexes and snapshots |
| Reports | Aggregated local index/intelligence/comparison data |
| Apple on-device AI (opt-in) | Evidence packages built locally from index + optional Deep Scan snippets |

## Apple on-device AI

When available and enabled, PathAtlas uses Apple’s on-device language model through system APIs. Availability depends on your Mac and macOS version. AI features are **optional**; you initiate Explain / Ask actions explicitly.

PathAtlas does not present mocked AI text as real model output in the shipping UI.

## Security-scoped access

macOS sandboxing requires you to grant folder access. PathAtlas stores **security-scoped bookmarks** so access can persist across launches. Removing a root from the workspace removes it from PathAtlas management; revoking access is also available in Finder/Get Info.

## What we do not claim

- Matching file metadata in Compare does **not** prove files are byte-identical.
- Timeline snapshots cannot restore deleted file contents.
- Beta builds may log diagnostic information locally during development; do not enable sharing of logs that contain paths you consider sensitive.

## Contact

Report privacy concerns via [GitHub Issues](https://github.com/cloudbydefault/PathAtlas/issues) on the private repository (avoid attaching real documents).
