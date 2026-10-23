# Beta demo fixtures & screenshot capture

Synthetic folder tree and automation for marketing screenshots. Not used by the shipping app.

## Capture (Terminal.app)

```bash
cd ~/PycharmProjects/PythonBench/PathAtlas
./beta-demo/test-capture-syntax.sh    # optional preflight
./beta-demo/capture-screenshots.sh
./beta-demo/approve-screenshots.sh    # after visual review
```

Outputs: `screenshots/staging/` → approved PNGs in `screenshots/`.

**Permissions:** Accessibility + Screen Recording for Terminal. Quit other PathAtlas instances before capture.

See [`../screenshots/README.md`](../screenshots/README.md).
