import SwiftUI

struct MyFoldersSection: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    var includeAnalyzeAction: Bool = true
    var onSelectForBackup: ((StandardUserFolder) -> Void)?
    @State private var showAnalyzeSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("My Folders")
                    .font(PathAtlasDesign.Typography.headline)
                Spacer()
                if includeAnalyzeAction {
                    Button("Analyze selected…") {
                        showAnalyzeSheet = true
                    }
                    .buttonStyle(PASecondaryButtonStyle())
                }
            }
            Text("Standard locations on this Mac. Opening a folder does not scan it until you choose Analyze.")
                .font(PathAtlasDesign.Typography.callout)
                .foregroundStyle(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: PathAtlasDesign.Spacing.md)],
                spacing: PathAtlasDesign.Spacing.md
            ) {
                ForEach(workspaceModel.standardUserFolders) { folder in
                    MyFolderCard(
                        folder: folder,
                        status: workspaceModel.standardFolderIndexStatus(folder),
                        onOpen: { workspaceModel.openStandardFolder(folder) },
                        onAnalyze: {
                            if let url = folder.url { workspaceModel.analyzeURL(url) }
                        },
                        onBackup: onSelectForBackup.map { handler in { handler(folder) } }
                            ?? nil
                    )
                }
                homeFolderCard
            }
        }
        .sheet(isPresented: $showAnalyzeSheet) {
            AnalyzeStandardFoldersSheet()
        }
    }

    private var homeFolderCard: some View {
        let home = StandardUserFolderDiscovery.homeDirectoryURL()
        let path = PathUtilities.standardizedPath(for: home)
        let readable = FileManager.default.isReadableFile(atPath: path)
        return MyFolderCard(
            folder: StandardUserFolder(
                kind: .documents,
                url: home,
                standardizedPath: path,
                availability: readable ? .available : .notReadable
            ),
            status: workspaceModel.indexStatusForPath(path),
            titleOverride: "Home",
            symbolOverride: "house.fill",
            onOpen: { workspaceModel.openURLInExplorer(home) },
            onAnalyze: { workspaceModel.analyzeURL(home) },
            onBackup: onSelectForBackup.map { _ in
                { workspaceModel.registerBackupSource(url: home) }
            }
        )
    }
}

private struct AnalyzeStandardFoldersSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedKinds: Set<StandardUserFolderKind> = []

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Analyze selected folders")
                .font(PathAtlasDesign.Typography.title)
            Text("PathAtlas will index only the folders you select. Nothing is copied to an archive.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                    ForEach(workspaceModel.standardUserFolders.filter(\.isUsable)) { folder in
                        Toggle(isOn: Binding(
                            get: { selectedKinds.contains(folder.kind) },
                            set: { on in
                                if on { selectedKinds.insert(folder.kind) } else { selectedKinds.remove(folder.kind) }
                            }
                        )) {
                            Text(folder.kind.displayName)
                                .font(PathAtlasDesign.Typography.body)
                        }
                    }
                }
            }
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Analyze") {
                    let chosen = workspaceModel.standardUserFolders.filter { selectedKinds.contains($0.kind) }
                    workspaceModel.analyzeStandardFolders(chosen)
                    dismiss()
                }
                .buttonStyle(PAPrimaryButtonStyle())
                .disabled(selectedKinds.isEmpty)
            }
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 360, minHeight: 320)
        .onAppear {
            selectedKinds = Set(
                workspaceModel.standardUserFolders
                    .filter { $0.isUsable && workspaceModel.standardFolderIndexStatus($0) == .notIndexed }
                    .map(\.kind)
            )
        }
    }
}

private struct MyFolderCard: View {
    let folder: StandardUserFolder
    let status: StandardFolderIndexStatus
    var titleOverride: String?
    var symbolOverride: String?
    let onOpen: () -> Void
    let onAnalyze: () -> Void
    var onBackup: (() -> Void)?

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.sm) {
                    Image(systemName: symbolOverride ?? folder.kind.symbolName)
                        .font(.system(size: 22))
                        .foregroundStyle(PathAtlasDesign.accent)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(titleOverride ?? folder.kind.displayName)
                            .font(PathAtlasDesign.Typography.headline)
                        statusLabel
                    }
                    Spacer(minLength: 0)
                }
                if folder.availability != .available {
                    Text(availabilityMessage)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(PathAtlasDesign.Semantic.statusWarning)
                }
                HStack(spacing: PathAtlasDesign.Spacing.sm) {
                    Button("Open", action: onOpen)
                        .buttonStyle(PASecondaryButtonStyle())
                        .disabled(!folder.isUsable)
                    Button("Analyze", action: onAnalyze)
                        .buttonStyle(PASecondaryButtonStyle())
                        .disabled(!folder.isUsable || status == .scanning)
                    if let onBackup {
                        Button("Use for backup", action: onBackup)
                            .buttonStyle(PASecondaryButtonStyle())
                            .disabled(!folder.isUsable)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }

    private var statusLabel: some View {
        Group {
            switch status {
            case .notIndexed:
                Text("Not analyzed yet")
                    .foregroundStyle(.secondary)
            case .scanning:
                Label("Analyzing…", systemImage: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.orange)
            case .ready(let scannedAt):
                Text("Analyzed \(scannedAt.formatted(date: .abbreviated, time: .shortened))")
                    .foregroundStyle(.secondary)
            case .unavailable(let message):
                Text(message)
                    .foregroundStyle(.secondary)
            }
        }
        .font(PathAtlasDesign.Typography.caption)
    }

    private var availabilityMessage: String {
        switch folder.availability {
        case .missing: "This folder could not be found on this Mac."
        case .notReadable: "PathAtlas does not have permission to access this folder yet."
        case .available: ""
        }
    }
}