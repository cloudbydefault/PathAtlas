import SwiftUI

struct IntelligenceView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var showDeepScanSheet = false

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
        .task {
            workspaceModel.refreshAIModelAvailability()
        }
        .onChange(of: workspaceModel.aiContextTargetKey) { _, _ in
            workspaceModel.clearAIResults()
        }
        .sheet(isPresented: $showDeepScanSheet) {
            DeepScanConsentSheet(isPresented: $showDeepScanSheet)
        }
    }

    private var headerBar: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            Label("Intelligence", systemImage: "sparkles")
                .font(PathAtlasDesign.Typography.headline)
            scanModeBadge
            Spacer()
            if case .running = workspaceModel.deepScanPhase {
                Button("Cancel Deep Scan") {
                    workspaceModel.cancelDeepScan()
                }
            } else if workspaceModel.folderIntelligencePhase == .analyzing {
                ProgressView()
                    .controlSize(.small)
            } else if workspaceModel.folderIntelligenceReport != nil {
                Button("Deep Scan…") {
                    showDeepScanSheet = true
                }
                .disabled(workspaceModel.folderIntelligencePhase == .indexNotReady)
                Button("Re-analyze") {
                    workspaceModel.refreshFolderIntelligenceAnalysis(forceRefresh: true)
                }
                .help("Quick Scan — refresh structural analysis from the index")
            }
        }
        .padding(.horizontal, PathAtlasDesign.Spacing.md)
        .padding(.vertical, PathAtlasDesign.Spacing.sm)
        .background(PathAtlasDesign.Colors.toolbarFill)
    }

    private var scanModeBadge: some View {
        Text(workspaceModel.intelligenceScanMode == .deep ? "Deep" : "Quick")
            .font(PathAtlasDesign.Typography.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(PathAtlasDesign.Colors.cardFill)
            .clipShape(Capsule())
            .help(workspaceModel.intelligenceScanMode == .deep ? "Deep Scan content merged" : "Metadata-only Quick Scan")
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
            if case .running(let progress) = workspaceModel.deepScanPhase {
                deepScanProgressView(progress)
            } else {
                VStack(spacing: PathAtlasDesign.Spacing.md) {
                    ProgressView("Quick Scan — indexed metadata…")
                    Text("Reading extension mix, layout markers, and manifest filenames from the SQLite index.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .failed(let message):
            PAEmptyStateView(
                symbolName: "exclamationmark.triangle",
                title: "Analysis Failed",
                message: message
            )
            .padding(PathAtlasDesign.Spacing.lg)
        case .unknownClassification, .complete:
            if case .running(let progress) = workspaceModel.deepScanPhase {
                deepScanProgressView(progress)
            } else if let report = workspaceModel.folderIntelligenceReport {
                FolderIntelligenceReportView(
                    report: report,
                    deepScanReport: workspaceModel.deepScanReport,
                    deepScanPhase: workspaceModel.deepScanPhase
                )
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

    private func deepScanProgressView(_ progress: DeepScanProgress) -> some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            ProgressView("Deep Scan in progress…")
            if let name = progress.currentFileName {
                Text(name)
                    .font(PathAtlasDesign.Typography.mono)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack(spacing: PathAtlasDesign.Spacing.md) {
                Label("\(progress.scanned) scanned", systemImage: "doc.text.magnifyingglass")
                Label("\(progress.skipped) skipped", systemImage: "forward.frame")
                Label("\(progress.failed) failed", systemImage: "exclamationmark.triangle")
                Label("\(progress.unsupported) unsupported", systemImage: "questionmark.circle")
            }
            .font(PathAtlasDesign.Typography.caption)
            .foregroundStyle(.secondary)
            Button("Cancel") { workspaceModel.cancelDeepScan() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PathAtlasDesign.Spacing.lg)
    }
}

struct DeepScanConsentSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Binding var isPresented: Bool
    @State private var enableOCR = false

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Deep Scan")
                .font(PathAtlasDesign.Typography.title)
            Text("Deep Scan reads supported files locally on your Mac to enrich Intelligence. Nothing is uploaded. Scripts are not executed.")
                .font(PathAtlasDesign.Typography.body)
            Group {
                Text("Limits (defaults)")
                    .font(PathAtlasDesign.Typography.headline)
                Text("• Up to 250 documents per scan\n• 5 MB per file\n• 25 MB total extracted text (snippets cached, not full documents)\n• iCloud placeholders are skipped")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle("Enable OCR for images (optional)", isOn: $enableOCR)
                .help("Uses Vision on selected image files only when enabled")
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }
                Button("Start Deep Scan") {
                    isPresented = false
                    workspaceModel.startDeepScan(enableOCR: enableOCR)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 420)
    }
}

struct FolderIntelligenceReportView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let report: FolderIntelligenceReport
    var deepScanReport: DeepScanReport?
    var deepScanPhase: DeepScanPhase = .idle

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                FolderUnderstandingAISection()
                AskPathAtlasSection()
                if let deep = deepScanReport {
                    deepScanSummarySection(deep)
                } else if deepScanPhase == .cancelled {
                    PACard {
                        Label("Deep Scan was cancelled.", systemImage: "stop.circle")
                            .foregroundStyle(.secondary)
                    }
                }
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
                if let deep = deepScanReport {
                    extractedDocumentsSection(deep)
                }
                scoresSection
            }
            .padding(PathAtlasDesign.Spacing.md)
        }
    }

    private func deepScanSummarySection(_ deep: DeepScanReport) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Text("Deep Scan results")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    if deep.isPartial {
                        Text("Partial")
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.orange)
                    }
                    Button("Clear Deep Scan") {
                        workspaceModel.clearDeepScanResults()
                    }
                    .controlSize(.small)
                }
                LabeledContent("Status") { Text(deep.completionStatus.rawValue.capitalized) }
                LabeledContent("Scanned") { Text("\(deep.stats.scanned)").monospacedDigit() }
                LabeledContent("Skipped") { Text("\(deep.stats.skipped)").monospacedDigit() }
                LabeledContent("Failed") { Text("\(deep.stats.failed)").monospacedDigit() }
                LabeledContent("Unsupported") { Text("\(deep.stats.unsupported)").monospacedDigit() }
                if !deep.recognizedDependencies.isEmpty {
                    LabeledContent("Dependencies") {
                        Text(deep.recognizedDependencies.prefix(8).joined(separator: ", "))
                            .lineLimit(2)
                    }
                }
            }
        }
    }

    private func extractedDocumentsSection(_ deep: DeepScanReport) -> some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Extracted documents")
                    .font(PathAtlasDesign.Typography.headline)
                ForEach(deep.documents.filter { $0.status == .scanned }.prefix(12)) { doc in
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            Task {
                                await workspaceModel.navigateToIntelligenceEvidence(nodeID: doc.nodeID, rootID: deep.rootID)
                            }
                        } label: {
                            HStack {
                                Text(doc.relativePath)
                                    .font(PathAtlasDesign.Typography.mono)
                                    .lineLimit(1)
                                Spacer()
                                Text(doc.formatLabel)
                                    .font(PathAtlasDesign.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        if let snippet = doc.snippet {
                            Text(snippet)
                                .font(PathAtlasDesign.Typography.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                    }
                    Divider()
                }
            }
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
