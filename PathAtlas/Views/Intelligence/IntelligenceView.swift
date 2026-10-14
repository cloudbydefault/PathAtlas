import SwiftUI

struct IntelligenceView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PAContentBackground())
        .task(id: workspaceModel.folderIntelligenceTargetKey) {
            workspaceModel.refreshFolderIntelligenceAnalysis()
        }
        .task(id: workspaceModel.indexReadyRootIDs.count) {
            workspaceModel.refreshFolderIntelligenceAnalysis()
        }
    }

    private var headerBar: some View {
        HStack {
            Label("Intelligence", systemImage: "sparkles")
                .font(PathAtlasDesign.Typography.headline)
            Spacer()
            if workspaceModel.folderIntelligencePhase == .analyzing {
                ProgressView()
                    .controlSize(.small)
            } else if let report = workspaceModel.folderIntelligenceReport {
                Button("Re-analyze") {
                    workspaceModel.refreshFolderIntelligenceAnalysis(forceRefresh: true)
                }
                .help("Refresh analysis from the current index")
                .accessibilityLabel("Re-analyze \(report.folderName)")
            }
        }
        .padding(.horizontal, PathAtlasDesign.Spacing.md)
        .padding(.vertical, PathAtlasDesign.Spacing.sm)
        .background(PathAtlasDesign.Colors.toolbarFill)
    }

    @ViewBuilder
    private var content: some View {
        switch workspaceModel.folderIntelligencePhase {
        case .idle, .noSelection:
            PAEmptyStateView(
                symbolName: "sparkles",
                title: "No Folder Selected",
                message: "Select a folder in Explorer or choose a workspace root to see structural intelligence."
            )
            .padding(PathAtlasDesign.Spacing.lg)
        case .indexNotReady:
            PAEmptyStateView(
                symbolName: "clock.arrow.circlepath",
                title: "Index Not Ready",
                message: "Wait for indexing to finish, or rescan the root, before analyzing this folder."
            )
            .padding(PathAtlasDesign.Spacing.lg)
        case .folderUnavailable:
            PAEmptyStateView(
                symbolName: "externaldrive.badge.exclamationmark",
                title: "Folder Unavailable",
                message: "The selected location is missing or inaccessible. Reconnect the root or choose another folder."
            )
            .padding(PathAtlasDesign.Spacing.lg)
        case .analyzing:
            VStack(spacing: PathAtlasDesign.Spacing.md) {
                ProgressView("Analyzing indexed metadata…")
                Text("Reading extension mix, layout markers, and manifest filenames from the SQLite index.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            PAEmptyStateView(
                symbolName: "exclamationmark.triangle",
                title: "Analysis Failed",
                message: message
            )
            .padding(PathAtlasDesign.Spacing.lg)
        case .unknownClassification, .complete:
            if let report = workspaceModel.folderIntelligenceReport {
                FolderIntelligenceReportView(report: report)
            } else {
                PAEmptyStateView(
                    symbolName: "questionmark.folder",
                    title: "No Report",
                    message: "Analysis finished without a report. Try re-analyzing."
                )
                .padding(PathAtlasDesign.Spacing.lg)
            }
        }
    }
}

struct FolderIntelligenceReportView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let report: FolderIntelligenceReport

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                summarySection
                explanationSection
                if !report.technologies.isEmpty {
                    technologiesSection
                }
                if !report.extensionHighlights.isEmpty {
                    categoriesSection
                }
                evidenceSection
                if !report.uncertaintyNotes.isEmpty {
                    uncertaintySection
                }
                scoresSection
            }
            .padding(PathAtlasDesign.Spacing.md)
        }
    }

    private var summarySection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text(report.folderName)
                    .font(PathAtlasDesign.Typography.title)
                Text(report.absolutePath)
                    .font(PathAtlasDesign.Typography.mono)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Divider()
                LabeledContent("Likely purpose") {
                    Text(report.inferredPurpose)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("Primary category") {
                    Text(report.primaryCategory.displayName)
                }
                LabeledContent("Confidence") {
                    Text(report.confidence.displayName)
                }
            }
        }
    }

    private var explanationSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Explanation")
                    .font(PathAtlasDesign.Typography.headline)
                Text(report.explanation)
                    .font(PathAtlasDesign.Typography.body)
                    .foregroundStyle(.primary)
                Text("Verified facts")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                ForEach(report.verifiedFacts, id: \.self) { fact in
                    Label(fact, systemImage: "checkmark.circle")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var technologiesSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Technologies & structures")
                    .font(PathAtlasDesign.Typography.headline)
                FlowLayoutTags(tags: report.technologies)
            }
        }
    }

    private var categoriesSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Main file categories")
                    .font(PathAtlasDesign.Typography.headline)
                ForEach(report.extensionHighlights) { row in
                    HStack {
                        Text(row.ext)
                            .font(PathAtlasDesign.Typography.mono)
                        Spacer()
                        Text("\(row.fileCount) files")
                            .monospacedDigit()
                        Text(ByteFormatting.string(for: row.logicalBytes))
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private var evidenceSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Supporting evidence")
                    .font(PathAtlasDesign.Typography.headline)
                ForEach(report.notablePaths) { item in
                    evidenceRow(item)
                }
            }
        }
    }

    @ViewBuilder
    private func evidenceRow(_ item: FolderIntelligenceEvidence) -> some View {
        if let nodeID = item.nodeID {
            Button {
                Task { await workspaceModel.navigateToIntelligenceEvidence(nodeID: nodeID, rootID: item.rootID) }
            } label: {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.kind)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                        Text(item.detail)
                            .font(PathAtlasDesign.Typography.body)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "arrow.right.circle")
                        .foregroundStyle(PathAtlasDesign.accent)
                }
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.kind)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                Text(item.detail)
                    .font(PathAtlasDesign.Typography.body)
            }
        }
    }

    private var uncertaintySection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Uncertainty")
                    .font(PathAtlasDesign.Typography.headline)
                ForEach(report.uncertaintyNotes, id: \.self) { note in
                    Label(note, systemImage: "questionmark.circle")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var scoresSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Category scoring")
                    .font(PathAtlasDesign.Typography.headline)
                if report.categoryScores.isEmpty {
                    Text("No heuristic category scores were recorded.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(report.categoryScores) { score in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(score.category.displayName)
                                Spacer()
                                Text("\(score.score)")
                                    .font(PathAtlasDesign.Typography.mono)
                            }
                            Text(score.rationale)
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }
}

private struct FlowLayoutTags: View {
    let tags: [String]

    var body: some View {
        HStack {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(PathAtlasDesign.Typography.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PathAtlasDesign.Colors.cardFill)
                    .clipShape(Capsule())
            }
            Spacer(minLength: 0)
        }
    }
}
