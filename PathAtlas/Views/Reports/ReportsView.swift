import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ReportsView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var initialCategory: ReportCategory?
    var initialFormat: ReportFormat?

    @State private var category: ReportCategory = .folderOverview
    @State private var format: ReportFormat = .html
    @State private var sections: Set<ReportSection> = ReportSection.defaults(for: .folderOverview)
    @State private var privacy = ReportPrivacyOptions()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.lg) {
                header
                configurationGrid
                privacySection
                previewSection
                exportSection
            }
            .padding(PathAtlasDesign.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: category) { _, newValue in
            sections = ReportSection.defaults(for: newValue)
            if !format.isSupported(for: newValue), let first = newValue.supportedFormats.first {
                format = first
            }
            Task { await refreshPreview() }
        }
        .onChange(of: format) { _, _ in Task { await refreshPreview() } }
        .onChange(of: sections) { _, _ in Task { await refreshPreview() } }
        .onChange(of: privacy) { _, _ in Task { await refreshPreview() } }
        .onChange(of: workspaceModel.selectedRootID) { _, _ in Task { await refreshPreview() } }
        .task { await refreshPreview() }
        .onAppear {
            if let initialCategory {
                category = initialCategory
                sections = ReportSection.defaults(for: initialCategory)
            }
            if let initialFormat { format = initialFormat }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
            Text("Reports")
                .font(PathAtlasDesign.Typography.title)
            Text("Export indexed metadata, intelligence, comparisons and timeline snapshots. No rescanning or cloud upload.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
        }
    }

    private var configurationGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: PathAtlasDesign.Spacing.lg, verticalSpacing: PathAtlasDesign.Spacing.md) {
            GridRow {
                Text("Report type").font(PathAtlasDesign.Typography.sectionLabel)
                Picker("Report type", selection: $category) {
                    ForEach(ReportCategory.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
            }
            GridRow {
                Text("Format").font(PathAtlasDesign.Typography.sectionLabel)
                Picker("Format", selection: $format) {
                    ForEach(category.supportedFormats) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
            }
            GridRow {
                Text("Scope").font(PathAtlasDesign.Typography.sectionLabel)
                VStack(alignment: .leading, spacing: 4) {
                    Text(workspaceModel.selectedRoot?.record.displayName ?? "No root selected")
                        .font(PathAtlasDesign.Typography.headline)
                    Text("Uses the selected workspace root and Explorer selection when set.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            GridRow {
                Text("Sections").font(PathAtlasDesign.Typography.sectionLabel)
                sectionToggles
            }
        }
    }

    private var sectionToggles: some View {
        let available = ReportSection.defaults(for: category)
        return FlowLayout(spacing: PathAtlasDesign.Spacing.xs) {
            ForEach(ReportSection.allCases.filter { available.contains($0) }) { section in
                Toggle(isOn: binding(for: section)) {
                    Text(section.displayName)
                        .font(PathAtlasDesign.Typography.caption)
                }
                .toggleStyle(.checkbox)
            }
        }
    }

    private var privacySection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Privacy")
                    .font(PathAtlasDesign.Typography.headline)
                Toggle("Include absolute filesystem paths", isOn: $privacy.includeAbsolutePaths)
                Toggle("Include hidden files in inventory", isOn: $privacy.includeHiddenFiles)
                Toggle("Include Deep Scan excerpts", isOn: $privacy.includeExtractedExcerpts)
                Toggle("Include AI explanation (current session only)", isOn: $privacy.includeAIExplanations)
                Text("Root-relative paths are used by default. Reports stay on this Mac unless you save them elsewhere.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var previewSection: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                Text("Preview")
                    .font(PathAtlasDesign.Typography.headline)
                switch workspaceModel.reportExportPhase {
                case .running(let progress, let message):
                    ProgressView(value: progress)
                    Text(message).font(PathAtlasDesign.Typography.caption)
                case .failed(let message):
                    Text(message).foregroundStyle(.red).font(PathAtlasDesign.Typography.caption)
                case .cancelled:
                    Text("Preview cancelled.").font(PathAtlasDesign.Typography.caption)
                default:
                    EmptyView()
                }
                if let preview = workspaceModel.reportPreview {
                    Text(preview.title).font(PathAtlasDesign.Typography.headline)
                    Text(preview.subtitle).font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
                    if let rows = preview.estimatedRows {
                        Text("Estimated rows: \(rows.formatted())").font(PathAtlasDesign.Typography.mono)
                    }
                    Divider()
                    ForEach(Array(preview.lineSamples.prefix(12).enumerated()), id: \.offset) { _, line in
                        Text(line).font(PathAtlasDesign.Typography.mono).lineLimit(1)
                    }
                    ForEach(preview.warnings, id: \.self) { warning in
                        Text(warning).font(PathAtlasDesign.Typography.caption).foregroundStyle(.orange)
                    }
                } else if case .idle = workspaceModel.reportExportPhase {
                    Text("Select options to build a preview from indexed data.")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var exportSection: some View {
        HStack(spacing: PathAtlasDesign.Spacing.sm) {
            Button("Export…") {
                presentSavePanel()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(!canExport)

            Button("Cancel") {
                workspaceModel.cancelReportExport()
            }
            .disabled(!isRunning)
        }
    }

    private var canExport: Bool {
        workspaceModel.selectedRootID != nil && !isRunning
    }

    private var isRunning: Bool {
        if case .running = workspaceModel.reportExportPhase { return true }
        return false
    }

    private func binding(for section: ReportSection) -> Binding<Bool> {
        Binding(
            get: { sections.contains(section) },
            set: { enabled in
                if enabled { sections.insert(section) } else { sections.remove(section) }
            }
        )
    }

    private func refreshPreview() async {
        guard workspaceModel.selectedRootID != nil else { return }
        await workspaceModel.refreshReportPreview(
            category: category,
            format: format,
            sections: sections,
            privacy: privacy
        )
    }

    private func presentSavePanel() {
        let config = ReportSavePanelConfiguration(
            defaultFilename: defaultFilename,
            allowedContentType: exportContentType,
            title: "Export Report",
            message: "Choose where to save the report."
        )
        Task {
            guard let url = await ReportSavePanelService.presentSavePanel(config) else { return }
            await workspaceModel.exportReport(
                to: url,
                category: category,
                format: format,
                sections: sections,
                privacy: privacy
            )
        }
    }

    private var defaultFilename: String {
        let root = workspaceModel.selectedRoot?.record.displayName.replacingOccurrences(of: " ", with: "-") ?? "PathAtlas"
        return "\(root)-\(category.rawValue).\(format.fileExtension)"
    }

    private var exportContentType: UTType {
        switch format {
        case .html: .html
        case .pdf: .pdf
        case .markdown: .plainText
        case .csv: .commaSeparatedText
        case .json: .json
        }
    }
}

/// Simple horizontal flow for checkbox groups.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let maxWidth = proposal.width ?? 640
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var frames: [CGRect] = []
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return (CGSize(width: maxWidth, height: y + rowHeight), frames)
    }
}
