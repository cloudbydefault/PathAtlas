# PathAtlas V1 — external archive / restore acceptance

**Status: Pending a real Mac + external-drive run.** This guide cannot be marked passed from unit tests or GitHub. Use only a new disposable external-drive test subfolder; **never choose your real central archive root**.

## Test v1 → v2 → restore

1. Use a connected external drive of any capacity with free space. Create a new empty folder named PathAtlas-V1-UAT on it, ensuring it does not contain an existing .pathatlas-backup-studio catalog.
2. Launch a Debug build from the feature branch. Prepare disposable fixtures:

~~~bash
cd ~/PycharmProjects/PythonBench/PathAtlas
bash scripts/v1-uat-fixtures.sh prepare
~~~

3. In Backup & Sync choose the reported build/v1-uat/Source as source, the external **TEST** subfolder as destination, Archive update as mode and optional SHA-256. Save a profile, Preview changes, then Start. Record v1 as completed before continuing.
4. Modify only the fixture source:

~~~bash
bash scripts/v1-uat-fixtures.sh mutate
~~~

5. From the saved profile Preview again. Confirm one new file, one changed file, one removed-from-source file retained in history. Start and complete v2.
6. In History > Backups restore versions v1 and v2 into **separate, empty, user-selected destinations**. Pick the actual root folder containing common.txt and verify:

~~~bash
bash scripts/v1-uat-fixtures.sh verify v1 '/absolute/restored-v1/root'
bash scripts/v1-uat-fixtures.sh verify v2 '/absolute/restored-v2/root'
~~~

Both commands must say PASS. Version 1 must still contain only-original.txt; version 2 must contain new.txt and the updated changed.txt. Inspect the source tree after each restore: it must not have been changed by PathAtlas.

## More release gates

- [ ] Cancel an in-progress **disposable** backup and resume; incomplete versions must not be available to restore.
- [ ] Safely eject and reconnect an external drive between jobs; confirm volume identity/trust behavior. Avoid forced physical unplug during writes, which risks filesystem damage.
- [ ] Verify error handling for inaccessible or insufficient-space test destinations (do not fill a real archive drive).
- [ ] Verify conflict handling when restoring into a non-empty disposable directory; no overwrite without explicit Replace.
- [ ] On a disposable cleanup file, test Storage Move to Trash confirmation; confirm active backup, archive and app-data paths are protected.
- [ ] On a synthetic folder exceeding 10,000 entries, test complete CSV/JSON inventory export and row counts.
- [ ] Check light/dark, narrow window, Finder/Dock icon and screenshot privacy.

## Results to record

| Gate | Status | Notes/evidence |
|---|---|---|
| Real external drive identified, format/capacity recorded | Pending | |
| Complete v1 backup | Pending | |
| Complete v2 backup | Pending | |
| v1 restore exact content comparison | Pending | |
| v2 restore exact content comparison | Pending | |
| Cancel/resume and reconnect | Pending | |
| Restore conflict protections | Pending | |
| Trash and large-export gates | Pending | |
| Screenshots reviewed | Pending | |

**Stop release** if restoring either version fails, a source is modified, the wrong drive is selected without trust, or protected content can be trashed. The script never touches an external drive: destination selection and actual backup runs are always manual.
