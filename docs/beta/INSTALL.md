# Installing PathAtlas 0.8.0 Beta 1

This private repository hosts beta **binary releases** for authorized testers with repository access. Builds are not offered as a public download.

## Download

1. Open the [v0.8.0-beta.1 prerelease](https://github.com/cloudbydefault/PathAtlas/releases/tag/v0.8.0-beta.1) on **cloudbydefault/PathAtlas** (private).
2. Download `PathAtlas-0.8.0-beta.1-macOS-universal.dmg`.
3. Verify SHA-256 using `PathAtlas-0.8.0-beta.1-macOS-universal.dmg.sha256` on the same release page:

   ```bash
   shasum -a 256 -c PathAtlas-0.8.0-beta.1-macOS-universal.dmg.sha256
   ```

   Expected DMG SHA-256: `39dd13ee2ad0beb9324ded8d1c692ac919aa6b42985afddcceeb38f349ee8d5f`

## Install

1. Open the DMG.
2. Drag **PathAtlas.app** to the **Applications** folder alias.
3. Eject the disk image.
4. Launch **PathAtlas** from Applications.

## First launch (unnotarized beta)

This build is **Apple Development signed** and **not notarized**. macOS Gatekeeper may block the first open.

1. Attempt to open PathAtlas once (you may see a security dialog).
2. Open **System Settings → Privacy & Security**.
3. Use **Open Anyway** for PathAtlas after the blocked attempt (wording varies by macOS version).
4. Confirm when prompted.

Do **not** disable Gatekeeper system-wide. PathAtlas does not strip quarantine attributes automatically.

## Upgrades

Quit PathAtlas, replace `PathAtlas.app` in Applications with a newer release from this repository. User data remains in:

`~/Library/Application Support/PathAtlas/`

## Rollback

Keep a copy of the previous `.app` or DMG. Replacing the app bundle does not remove Application Support unless you delete it manually.
