import Foundation

enum ReportMarkdownSerializer {
    static func render(document: ReportDocumentPayload, sections: Set<ReportSection>, privacy: ReportPrivacyOptions) -> String {
        switch document {
        case .overview(let payload):
            return renderOverview(payload, sections: sections, privacy: privacy)
        case .inventory(let payload):
            return renderInventory(payload, sections: sections)
        case .intelligence(let payload):
            return renderIntelligence(payload, sections: sections, privacy: privacy)
        case .comparison(let payload):
            return renderComparison(payload, sections: sections)
        }
    }

    private static func renderOverview(_ payload: ReportOverviewPayload, sections: Set<ReportSection>, privacy: ReportPrivacyOptions) -> String {
        var md = "# PathAtlas Folder Overview\n\n"
        md += provenanceBlock(payload.provenance)
        if sections.contains(.summaryStatistics) {
            md += "## Summary\n\n| Metric | Value |\n| --- | --- |\n"
            md += "| Files | \(payload.fileCount) |\n| Folders | \(payload.directoryCount) |\n"
            md += "| Logical size | \(ByteFormatting.string(for: payload.logicalBytes)) |\n"
            md += "| Allocated size | \(ByteFormatting.string(for: payload.allocatedBytes)) |\n\n"
        }
        if sections.contains(.structuralIntelligence), let intel = payload.intelligence {
            md += "## Structural Intelligence\n\n**\(intel.primaryCategory.displayName)** (\(intel.confidence.displayName))\n\n\(intel.explanation)\n\n"
        }
        md += warnings(payload.warnings)
        return md
    }

    private static func renderInventory(_ payload: ReportInventoryPayload, sections: Set<ReportSection>) -> String {
        var md = "# PathAtlas Detailed Inventory\n\n"
        md += provenanceBlock(payload.provenance)
        guard sections.contains(.inventoryRows) else { return md }
        md += "## Entries\n\n| Path | Kind | Logical | Modified |\n| --- | --- | --- | --- |\n"
        for row in payload.rows.prefix(50_000) {
            md += "| \(escapePipe(row.displayPath)) | \(row.kind) | \(ByteFormatting.string(for: row.logicalSize)) | \(formatDate(row.modificationDate)) |\n"
        }
        md += warnings(payload.warnings)
        return md
    }

    private static func renderIntelligence(_ payload: ReportIntelligencePayload, sections: Set<ReportSection>, privacy: ReportPrivacyOptions) -> String {
        var md = "# PathAtlas Intelligence Report\n\n"
        md += provenanceBlock(payload.provenance)
        if sections.contains(.intelligenceFacts), let intel = payload.intelligence {
            md += "## Classification\n\n\(intel.inferredPurpose)\n\n"
            for fact in intel.verifiedFacts { md += "- \(fact)\n" }
            md += "\n"
        }
        if sections.contains(.aiExplanation), let ai = payload.aiExplanation {
            md += "## AI explanation (session)\n\n\(ai.purposeSummary)\n\n"
        }
        md += warnings(payload.warnings)
        return md
    }

    private static func renderComparison(_ payload: ReportComparisonPayload, sections: Set<ReportSection>) -> String {
        let title = payload.isTimeline ? "Timeline Report" : "Comparison Report"
        var md = "# PathAtlas \(title)\n\n"
        md += provenanceBlock(payload.provenance)
        if sections.contains(.timelineDisclosure), payload.isTimeline {
            md += "> Snapshots preserve metadata only. Deleted files cannot be restored.\n\n"
        }
        if sections.contains(.comparisonSummary) {
            let s = payload.result.summary
            md += "## Summary\n\nOnly in A: \(s.onlyInA) · Only in B: \(s.onlyInB) · Changed: \(s.metadataDiffers + s.typeDiffers)\n\n"
        }
        if sections.contains(.comparisonChanges) {
            md += "## Changes\n\n| Status | Path |\n| --- | --- |\n"
            for row in payload.result.rows.prefix(20_000) {
                md += "| \(row.status.displayName) | \(escapePipe(row.scopeRelativePath)) |\n"
            }
        }
        md += warnings(payload.warnings)
        return md
    }

    private static func provenanceBlock(_ p: ReportProvenance) -> String {
        "**Root:** \(p.rootDisplayName) · **Scope:** \(p.scopeRelativePath.isEmpty ? "(root)" : p.scopeRelativePath)\n\n"
    }

    private static func warnings(_ items: [String]) -> String {
        guard !items.isEmpty else { return "" }
        return items.map { "> \($0)" }.joined(separator: "\n") + "\n"
    }

    private static func escapePipe(_ value: String) -> String {
        value.replacingOccurrences(of: "|", with: "\\|")
    }

    private static func formatDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return ISO8601DateFormatter().string(from: date)
    }
}
