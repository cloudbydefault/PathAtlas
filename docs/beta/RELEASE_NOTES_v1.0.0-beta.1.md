# PathAtlas 1.0.0 Beta 1 — V1 personal preview

**Tag:** `v1.0.0-beta.1`  
**Audience:** Personal use on authorized machines with access to the private **cloudbydefault/PathAtlas** repository.

This is the first downloadable build of the **redesigned V1** application. The previous **[0.8.0 Beta 1](RELEASE_NOTES_v0.8.0-beta.1.md)** release remains available and unchanged.

## What’s new

| Area | Highlights |
|------|------------|
| **Home** | Mac storage capacity, saved backup profiles, shortcuts to standard user folders. |
| **Backup & Sync** | Archive-preserving incremental backup, preview, SHA-256 verification, restore workflows. |
| **Explorer** | Folder indexing, summaries, large-subfolder insight, streaming CSV/JSON inventories. |
| **Storage** | Indexed large items review and confirmed cleanup where supported. |
| **History** | Backup versions, selective restore, compare, timeline snapshots, report exports. |

New **PathAtlas** application icon (blue atlas mark). Existing workspace data under `~/Library/Application Support/PathAtlas/` remains compatible — installing this build does not reset profiles, indices, or archives.

## Download & verify

1. Download `PathAtlas-1.0.0-beta.1-macOS-universal.dmg` from the **v1.0.0-beta.1** prerelease on GitHub.
2. Verify SHA-256 using `PathAtlas-1.0.0-beta.1-macOS-universal.dmg.sha256` on the same release page:

```bash
shasum -a 256 -c PathAtlas-1.0.0-beta.1-macOS-universal.dmg.sha256
```

Expected DMG SHA-256 (maintainer build 2025-11-22):

`39ebfaed884dbde81b1fb9c07f50b345bf1cc5fa22188e35363473c90737e57d`

3. Open the DMG, drag **PathAtlas** to Applications (or your user `~/Applications` folder).

## Signing & Gatekeeper

This build is **Apple Development** signed with hardened runtime where a valid development identity is available — **not** Developer ID signed and **not notarized**.

- On the maintainer Mac used to produce the release, install and launch are typically frictionless.
- After downloading on another Mac, macOS Gatekeeper may block or require manual approval (**Open** from Finder context menu or **Privacy & Security**).
- If the build was produced with ad-hoc signing (`PATHATLAS_ADHOC_RELEASE=1`), treat it as **personal local use only** — do not redistribute.

## Known limitations

- **Personal preview** — not a general-availability release.
- **External-drive backup/restore** — automated tests cover core logic; full real-volume acceptance UAT is **not yet complete**. Verify your own destinations before trusting irreplaceable data.
- Archive Update is **not** a mirror; removing files from the Mac does not automatically purge archived history.
- Structure Timeline stores **metadata only** — it cannot restore file contents.
- No in-app update channel; install new releases manually from GitHub.

See also [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) (0.8 beta baseline) and [V1 external archive UAT](../V1_EXTERNAL_ARCHIVE_UAT.md).

## Requirements

- macOS 15.0 or later
- Apple Silicon or Intel (universal binary when both architectures are present in the build)