# PathAtlas V1 screenshots and release checklist

**Current state:** V1 screenshots still require capture and visual review on the user's Mac. Existing beta-demo/capture-screenshots.sh hardcodes v0.8 navigation (Overview, File Types, Intelligence, Compare, Timeline, Reports) and **must be adapted before reuse**.

## Screenshot handoff

1. Use the existing fictional demo fixtures in beta-demo/fixtures/DemoWorkspace. Do not capture personal Downloads, private filenames or real archive profiles.
2. Close all PathAtlas instances first. Build with ./scripts/run-app.sh, then quit PathAtlas and launch the Debug executable with a separate ignored storage root:

~~~bash
cd ~/PycharmProjects/PythonBench/PathAtlas
mkdir -p build/v1-demo-storage build/v1-demo-input screenshots/staging
ditto beta-demo/fixtures/DemoWorkspace build/v1-demo-input/DemoWorkspace
PATHATLAS_STORAGE_ROOT="$PWD/build/v1-demo-storage" \
  "$PWD/build/DerivedData/Build/Products/Debug/PathAtlas.app/Contents/MacOS/PathAtlas"
~~~

3. Analyze only demo paths. In another Terminal window, navigate to each page and take an interactive **window-only** screenshot with screencapture -i -x; press Space to select the PathAtlas window:

~~~bash
screencapture -i -x screenshots/staging/01-v1-home.png
screencapture -i -x screenshots/staging/02-v1-backup.png
screencapture -i -x screenshots/staging/03-v1-explorer.png
screencapture -i -x screenshots/staging/04-v1-storage.png
screencapture -i -x screenshots/staging/05-v1-history.png
~~~

4. **Inspect each screenshot visually** for real usernames, paths, private content, real volume identifiers, notifications and sensitive text. The automated screenshot validator does not reliably detect text embedded in pixels.
5. After approval, optimize images and move to screenshots/. Add 01-v1-home.png as the README hero and 02–05 as secondary images. Do not commit staging automatically. The old beta-demo/approve-screenshots.sh expects v0.8 filenames and must not be used unchanged.

## Release preparation (not approval to publish)

- [ ] Real external-drive UAT passes; see V1_EXTERNAL_ARCHIVE_UAT.md.
- [ ] Capture, review and embed the five actual V1 screenshots into README.
- [ ] Review/update README, CHANGELOG, beta notes and known limitations.
- [ ] Review and merge the feature branch into main after explicit approval.
- [ ] Choose and set prerelease version (proposed v1.0.0-beta.1).
- [ ] Update scripts/package-beta-dmg.sh, which is **hardcoded to v0.8.0-beta.1**; keep the existing published beta intact.
- [ ] Build, test, sign, check universal architectures, package DMG and calculate SHA-256; verify correct Finder/Dock icon, installation and Gatekeeper behavior.
- [ ] Publish a new GitHub prerelease only after user authorizes release, then validate downloads and README links.

Track status in [Issue #1](https://github.com/cloudbydefault/PathAtlas/issues/1).
