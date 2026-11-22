import SwiftUI

struct FolderIntelligenceInspectorSection: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let node: IndexedNodeRow
    var allowsIntelligenceNavigation: Bool = true

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Label("Understanding", systemImage: "sparkles")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    if allowsIntelligenceNavigation {
                        Button("Open Intelligence") {
                            workspaceModel.selectedSection = .intelligence
                        }
                        .controlSize(.small)
                    }
                }

                compactBody
            }
        }
        .task(id: workspaceModel.folderIntelligenceTargetKey) {
            if node.kind == .directory || node.kind == .package {
                workspaceModel.refreshFolderIntelligenceAnalysis()
            }
        }
    }

    @ViewBuilder
    private var compactBody: some View {
        switch workspaceModel.folderIntelligencePhase {
        case .analyzing:
            ProgressView("Analyzing…")
                .controlSize(.small)
        case .indexNotReady:
            Text("Index not ready for this root.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        case .folderUnavailable:
            Text("Folder unavailable.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(message)
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        case .unknownClassification, .complete:
            if let report = workspaceModel.folderIntelligenceReport,
               report.nodeID == node.id || report.absolutePath == node.absolutePath {
                Text(report.inferredPurpose)
                    .font(PathAtlasDesign.Typography.body)
                Text(report.primaryCategory.displayName)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                Text("Confidence: \(report.confidence.displayName)")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            } else if let ai = workspaceModel.aiExplanation,
                      ai.folderNodeID == node.id,
                      workspaceModel.aiExplainPhase == .complete {
                Text(ai.purposeSummary)
                    .font(PathAtlasDesign.Typography.body)
                    .lineLimit(3)
                Label("AI-generated (explicit)", systemImage: "sparkles")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Select this folder in Intelligence for a full report.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        default:
            Text("Analysis will appear when the index is ready.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }
}
