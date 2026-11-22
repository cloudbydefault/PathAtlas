# Inventory export limits (Phase G)

## Current behavior

Detailed inventory exports (CSV, JSON, HTML, PDF, Markdown) load rows through `ReportDataProvider.loadInventory`, which iterates the indexed subtree with `forEachComparisonSubtreeRecord` and stops at:

| Format | Row cap |
|--------|---------|
| CSV / JSON / HTML / Markdown | **250,000** rows (`inventoryRowLimit`) |
| PDF | Lower cap (`pdfInventoryRowLimit`) |

When the cap is hit:

- `ReportInventoryPayload.truncated` is set to **true**
- A warning is included: `Inventory listing truncated at N rows.`
- JSON exports include `"truncated": true` in the schema

Explorer **Export Inventory** uses the same pipeline.

## What we do not claim

PathAtlas must **not** market “export every file” for trees larger than the cap unless streaming is implemented.

## Planned streaming approach (release blocker fix)

1. **Serialize from SQLite in chunks** — avoid building `[ReportInventoryRow]` entirely in memory; write CSV/JSON incrementally to a temp file.
2. **JSON** — emit `rows` as a streaming array or NDJSON variant with schema bump (`pathatlas.report.v2`).
3. **Progress UI** — surface truncation or byte/count progress in the export sheet.
4. **Tests** — fixture DB with > cap rows in a temp store only; assert no silent truncation (explicit flag) and eventual full row count with streaming enabled.

## Streaming export (v0.9+)

CSV and JSON **Detailed Inventory** exports from Reports and Explorer use `ReportStreamingInventoryExporter`:

- Writes rows in SQLite `ORDER BY relative_path` order (deterministic).
- No in-memory row array; bounded batch I/O.
- JSON schema: `pathatlas.report.stream.v1` with `truncated: false` and final `totalListed`.
- HTML / PDF / Markdown still use the legacy capped pipeline.

For trees above ~250k rows, use **CSV or JSON** only.