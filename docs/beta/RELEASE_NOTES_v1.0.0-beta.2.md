# PathAtlas 1.0.0 Beta 2 — Explorer export & UI corrections

**Tag:** `v1.0.0-beta.2`  
**Build:** 3  
**Audience:** Personal use on authorized machines with access to the private **cloudbydefault/PathAtlas** repository.

This build fixes Explorer inventory export and removes Intelligence from the active UI. **Beta 1** (`v1.0.0-beta.1`) remains available unchanged.

## Highlights

| Area | What changed |
|------|----------------|
| **Explorer export** | Setup sheet → native Save dialog; streaming CSV/JSON with progress, cancel, and completion actions (Open / Reveal in Finder). Validated on ~148,000 indexed files. |
| **Explorer UI** | Export Inventory, Copy Summary, Back Up This Folder; no Intelligence / “Analyzing…” inspector churn. |
| **README** | Approved Home screenshot on GitHub. |
| **Indexing** | No rescan required; existing Application Support data and indexes remain compatible. |

## Download & verify

1. Download `PathAtlas-1.0.0-beta.2-macOS-universal.dmg` from the **v1.0.0-beta.2** prerelease.
2. Verify SHA-256 using the `.sha256` file on the same release page:

```bash
shasum -a 256 -c PathAtlas-1.0.0-beta.2-macOS-universal.dmg.sha256
```

3. Open the DMG and install **PathAtlas** to Applications or `~/Applications`.

## Signing & Gatekeeper

Apple **Development** signed with hardened runtime when a valid development identity is available — **not** Developer ID signed and **not notarized**.

- External-drive backup/restore acceptance on real volumes is **not** claimed complete in this release.

## Known limitations

- Personal preview — install updates manually from GitHub.
- Structure Timeline is metadata-only; Archive Update is not a mirror.
- Intelligence sources may remain on disk for compatibility; the feature is not exposed in this build.