import Foundation

enum ReportCSVSerializer {
    static func render(document: ReportDocumentPayload, sections: Set<ReportSection>) -> String {
        switch document {
        case .inventory(let payload):
            return renderInventory(payload, sections: sections)
        case .comparison(let payload):
            return renderComparison(payload, sections: sections)
        case .overview, .intelligence:
            return ReportCSVFormatting.row(["error", "CSV export is not supported for this report type."])
        }
    }

    private static func renderInventory(_ payload: ReportInventoryPayload, sections: Set<ReportSection>) -> String {
        guard sections.contains(.inventoryRows) else {
            return ReportCSVFormatting.row(["message", "No inventory section selected"])
        }
        var lines = [ReportCSVFormatting.row(["path", "kind", "extension", "logical_bytes", "allocated_bytes", "modified_iso"])]
        for row in payload.rows {
            lines.append(ReportCSVFormatting.row([
                row.displayPath,
                row.kind,
                row.fileExtension ?? "",
                String(row.logicalSize),
                String(row.allocatedSize),
                row.modificationDate.map { ISO8601DateFormatter().string(from: $0) } ?? ""
            ]))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func renderComparison(_ payload: ReportComparisonPayload, sections: Set<ReportSection>) -> String {
        guard sections.contains(.comparisonChanges) else {
            return ReportCSVFormatting.row(["message", "No comparison changes section selected"])
        }
        var lines = [ReportCSVFormatting.row(["status", "path", "metadata_diffs"])]
        for row in payload.result.rows {
            lines.append(ReportCSVFormatting.row([
                row.status.displayName,
                row.scopeRelativePath,
                row.metadataDiffs.map(\.displayName).joined(separator: "; ")
            ]))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
