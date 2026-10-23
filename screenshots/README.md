# Marketing screenshots (fictional demo data)

PNG files here are captured from a **real PathAtlas build** using synthetic folders under `/tmp/PathAtlasBetaDemo`. They must not show personal desktops, paths, or documents.

## Capture workflow

```bash
cd ~/PycharmProjects/PythonBench/PathAtlas
./beta-demo/test-capture-syntax.sh    # optional preflight
./beta-demo/capture-screenshots.sh
./beta-demo/approve-screenshots.sh    # after visual review
```

Captures land in `screenshots/staging/` first (Git-ignored). `approve-screenshots.sh` copies approved PNGs into this directory for commit.

## Expected files

| File | Content |
|------|---------|
| `01-overview.png` | Overview dashboard |
| `02-explorer.png` | Explorer, nested demo folders |
| `03-file-types.png` | File Types breakdown |
| `04-intelligence.png` | Structural Intelligence on demo project folder |
| `05-apple-ai.png` | Optional — real on-device AI output only |
| `06-compare.png` | CompareLeft vs CompareRight fixture diffs |
| `07-timeline.png` | Two snapshots on DemoWorkspace |
| `08-reports.png` | Reports HTML preview |

Use dark mode and ~1400×900 window (the capture script sets this automatically).
