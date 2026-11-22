import Foundation

struct StreamingInventoryExportResult: Sendable, Equatable {
    let totalRows: Int
    let truncated: Bool
    let warnings: [String]
}

typealias StreamingInventoryProgressHandler = @Sendable (_ fraction: Double, _ processed: Int, _ total: Int, _ status: String) -> Void

enum ReportStreamingInventoryExporter: Sendable {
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

        let totalEstimate = try await database.countComparisonSubtreeRecords(under: anchorNodeID)
        var written = 0
        let provider = ReportDataProvider()

        do {
            try await database.forEachComparisonSubtreeRecord(under: anchorNodeID, batchSize: batchSize) { record in
                if isCancelled() { throw ReportError.cancelled }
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
                written += 1
                if written % batchSize == 0 || written == totalEstimate {
                    let p = totalEstimate > 0 ? min(0.98, Double(written) / Double(totalEstimate)) : 0.5
                    progress(p, written, totalEstimate, "Writing CSV")
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw error
        }

        try handle.close()
        progress(0.99, written, totalEstimate, "Finalizing file on disk")
        try ReportExportService.publishAtomically(tempFile: temp, to: destinationURL)

        progress(1.0, written, totalEstimate, "Complete")
        return StreamingInventoryExportResult(totalRows: written, truncated: false, warnings: warnings)
    }

    static func exportJSON(
        database: SQLiteIndexDatabase,
        anchorNodeID: Int64,
        provenance: ReportProvenance,
        privacy: ReportPrivacyOptions,
        destinationURL: URL,
        indexIsComplete: Bool,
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

        let totalEstimate = try await database.countComparisonSubtreeRecords(under: anchorNodeID)
        var written = 0
        var first = true
        let provider = ReportDataProvider()

        do {
            try await database.forEachComparisonSubtreeRecord(under: anchorNodeID, batchSize: batchSize) { record in
                if isCancelled() { throw ReportError.cancelled }
                let row = provider.mapRecord(record, privacy: privacy)
                if !privacy.includeHiddenFiles && row.isHidden { return }
                let rowData = try encoder.encode(row)
                let rowJSON = String(decoding: rowData, as: UTF8.self)
                let prefix = first ? "" : ","
                first = false
                try handle.write(contentsOf: Data((prefix + rowJSON).utf8))
                written += 1
                if written % batchSize == 0 || written == totalEstimate {
                    let p = totalEstimate > 0 ? min(0.98, Double(written) / Double(totalEstimate)) : 0.5
                    progress(p, written, totalEstimate, "Writing JSON")
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw error
        }

        let footer = "],\"totalListed\":\(written)}"
        try handle.write(contentsOf: Data(footer.utf8))
        try handle.close()
        progress(0.99, written, totalEstimate, "Finalizing file on disk")
        try ReportExportService.publishAtomically(tempFile: temp, to: destinationURL)

        progress(1.0, written, totalEstimate, "Complete")
        return StreamingInventoryExportResult(totalRows: written, truncated: false, warnings: warnings)
    }

    private static func jsonStringArray(_ items: [String]) throws -> String {
        let data = try encoder.encode(items)
        return String(decoding: data, as: UTF8.self)
    }
}