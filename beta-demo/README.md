# Beta demo fixtures (private repo)

Synthetic folder tree for marketing screenshots. **Not used by the shipping app.**

- Run `./generate-fixtures.sh` to recreate `fixtures/DemoWorkspace/`.
- Launch PathAtlas with isolated storage:

  ```bash
  PATHATLAS_STORAGE_ROOT="$(pwd)/storage" \
    ~/Applications/PathAtlas.app/Contents/MacOS/PathAtlas
  ```

- Add `fixtures/DemoWorkspace` via **Choose Folders or Files…** (⌘⇧O).
- Never point demo storage at `~/Library/Application Support/PathAtlas/`.
