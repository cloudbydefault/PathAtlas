import Foundation

struct StreamingInventoryExportResult: Sendable, Equatable {
    let totalRows: Int
    let truncated: Bool
    let warnings: [String]
}

typealias StreamingInventoryProgressHandler = @Sendable (_ fraction: Double, _ processed: Int, _ total: Int, _ status: String) -> Void

enum ReportStreamingInventoryExporter: Sendable {
    private final class RowWriteState: @unchecked Sendable {
        var written = 0
        var firstJSONRow = true
    }

    private static let batchSize = 512
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static func exportCSV(
        database: SQLiteIndexDatabase,
        anchorNodeID: Int64,
        provenance: ReportProvenance,
        privacy: ReportPrivacyOptions,
        destinationURL: URL,
        indexIsComplete: Bool,
        totalEstimate: Int?,
        isCancelled: @Sendable () -> Bool,
        progress: StreamingInventoryProgressHandler
    ) async throws -> StreamingInventoryExportResult {
        let temp = destinationURL.deletingPathExtension().appendingPathExtension("pathatlas-export.tmp")
        if FileManager.default.fileExists(atPath: temp.path) {
            try FileManager.default.removeItem(at: temp)
        }
        FileManager.default.createFile(atPath: temp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temp)
        defer { try? handle.close() }

        var warnings: [String] = []
        if !indexIsComplete {
            warnings.append("Index scan is incomplete; exported inventory may be missing paths.")
        }
        warnings.append("Complete inventory exported via streaming (no row cap).")

        let header = ReportCSVFormatting.row(["path", "kind", "extension", "logical_bytes", "allocated_bytes", "modified_iso"])
        try handle.write(contentsOf: Data((header + "\n").utf8))

        let total = totalEstimate ?? 0
        progress(0, 0, total, total > 0 ? "Starting export (\(total.formatted()) entries)…" : "Opening index cursor…")

        let state = RowWriteState()
        let provider = ReportDataProvider()

        do {
            try await database.exportSubtreeScan(
                under: anchorNodeID,
                batchSize: batchSize,
                isCancelled: isCancelled
            ) { record in
                let row = provider.mapRecord(record, privacy: privacy)
                if !privacy.includeHiddenFiles && row.isHidden { return }
                let line = ReportCSVFormatting.row([
                    row.displayPath,
                    row.kind,
                    row.fileExtension ?? "",
                    String(row.logicalSize),
                    String(row.allocatedSize),
                    row.modificationDate.map { ISO8601DateFormatter().string(from: $0) } ?? ""
                ]) + "\n"
                try handle.write(contentsOf: Data(line.utf8))
                state.written += 1
                if state.written == 1 {
                    progress(
                        total > 0 ? min(0.05, 1.0 / Double(total)) : 0.02,
                        state.written,
                        max(total, state.written),
                        "Writing CSV"
                    )
                } else if state.written % batchSize == 0 {
                    let effectiveTotal = max(total, state.written)
                    let p = effectiveTotal > 0 ? min(0.98, Double(state.written) / Double(effectiveTotal)) : 0.5
                    progress(p, state.written, effectiveTotal, "Writing CSV")
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw error
        }

        try handle.close()
        let finalTotal = max(total, state.written)
        progress(0.99, state.written, finalTotal, "Finalizing file on disk")
        try ReportExportService.publishAtomically(tempFile: temp, to: destinationURL)

        progress(1.0, state.written, finalTotal, "Complete")
        return StreamingInventoryExportResult(totalRows: state.written, truncated: false, warnings: warnings)
    }

    static func exportJSON(
        database: SQLiteIndexDatabase,
        anchorNodeID: Int64,
        provenance: ReportProvenance,
        privacy: ReportPrivacyOptions,
        destinationURL: URL,
        indexIsComplete: Bool,
        totalEstimate: Int?,
        isCancelled: @Sendable () -> Bool,
        progress: StreamingInventoryProgressHandler
    ) async throws -> StreamingInventoryExportResult {
        let temp = destinationURL.deletingPathExtension().appendingPathExtension("pathatlas-export.tmp")
        if FileManager.default.fileExists(atPath: temp.path) {
            try FileManager.default.removeItem(at: temp)
        }
        FileManager.default.createFile(atPath: temp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temp)
        defer { try? handle.close() }

        var warnings: [String] = []
        if !indexIsComplete {
            warnings.append("Index scan is incomplete; exported inventory may be missing paths.")
        }
        warnings.append("Complete inventory exported via streaming (no row cap).")

        let provenanceData = try encoder.encode(provenance)
        let provenanceJSON = String(decoding: provenanceData, as: UTF8.self)
        let header = """
        {"schemaVersion":"pathatlas.report.stream.v1","category":"detailedInventory","truncated":false,"provenance":\(provenanceJSON),"warnings":\(try jsonStringArray(warnings)),"rows":[
        """
        try handle.write(contentsOf: Data(header.utf8))

        let total = totalEstimate ?? 0
        progress(0, 0, total, total > 0 ? "Starting export (\(total.formatted()) entries)…" : "Opening index cursor…")

        let state = RowWriteState()
        let provider = ReportDataProvider()

        do {
            try await database.exportSubtreeScan(
                under: anchorNodeID,
                batchSize: batchSize,
                isCancelled: isCancelled
            ) { record in
                let row = provider.mapRecord(record, privacy: privacy)
                if !privacy.includeHiddenFiles && row.isHidden { return }
                let rowData = try encoder.encode(row)
                let rowJSON = String(decoding: rowData, as: UTF8.self)
                let prefix = state.firstJSONRow ? "" : ","
                state.firstJSONRow = false
                try handle.write(contentsOf: Data((prefix + rowJSON).utf8))
                state.written += 1
                if state.written == 1 {
                    progress(
                        total > 0 ? min(0.05, 1.0 / Double(total)) : 0.02,
                        state.written,
                        max(total, state.written),
                        "Writing JSON"
                    )
                } else if state.written % batchSize == 0 {
                    let effectiveTotal = max(total, state.written)
                    let p = effectiveTotal > 0 ? min(0.98, Double(state.written) / Double(effectiveTotal)) : 0.5
                    progress(p, state.written, effectiveTotal, "Writing JSON")
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw error
        }

        let footer = "],\"totalListed\":\(state.written)}"
        try handle.write(contentsOf: Data(footer.utf8))
        try handle.close()
        let finalTotal = max(total, state.written)
        progress(0.99, state.written, finalTotal, "Finalizing file on disk")
        try ReportExportService.publishAtomically(tempFile: temp, to: destinationURL)

        progress(1.0, state.written, finalTotal, "Complete")
        return StreamingInventoryExportResult(totalRows: state.written, truncated: false, warnings: warnings)
    }

    private static func jsonStringArray(_ items: [String]) throws -> String {
        let data = try encoder.encode(items)
        return String(decoding: data, as: UTF8.self)
    }
}