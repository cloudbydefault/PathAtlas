# Known limitations — 0.8.0 Beta 1

## Platform and distribution

- **macOS 15+** required for the core app experience described in the beta README.
- Beta DMG is **Apple Development signed**, **not notarized**. Gatekeeper may require manual approval for trusted testers.
- No automatic update channel in this beta; install new releases manually from GitHub.

## Indexing and access

- Indexing requires valid **security-scoped bookmark** access; stale bookmarks must be reconnected.
- Very large trees may take time to scan; scans can be cancelled where the UI provides cancellation.
- Network volumes and permission-restricted locations may index partially or show errors.

## Intelligence and AI

- **Structural Intelligence** is heuristic and metadata-based—not a guarantee of folder purpose.
- **Deep Scan** supports a defined set of formats; results may be partial; OCR for images is off by default.
- **Apple on-device AI** requires compatible hardware/software and model availability; unavailable systems hide or disable AI actions.

## Compare and Timeline

- Compare operates on **indexed metadata** only; unindexed paths are not included.
- Timeline snapshots are **metadata backups** of indexes, not full file archives.
- Snapshot retention policies may prune older snapshots when configured limits are reached.

## Reports

- PDF/HTML layout targets practical sharing; extremely wide tables may paginate or truncate for readability.
- CSV formula injection escaping is applied for exports; always review exports before opening in Excel from untrusted sources.

## Beta quality

- This is a **prerelease**: expect rough edges, UI polish issues, and breaking changes before 1.0.
- Performance on very large workspaces is still being tuned.
