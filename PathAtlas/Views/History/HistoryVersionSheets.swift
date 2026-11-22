import SwiftUI

struct HistoryVersionBrowserSheet: View {
    @Environment(\.dismiss) private var dismiss
    let profile: BackupProfile
    let detail: BackupVersionDetail
    let entries: [BackupManifestEntry]
    let onRestoreSelection: (Set<String>?, Bool) -> Void

    @State private var search = ""
    @State private var selected = Set<String>()

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Version \(detail.version)")
                        .font(PathAtlasDesign.Typography.title)
                    Text(detail.sourceDisplayName)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
            }

            TextField("Search files", text: $search)
                .textFieldStyle(.roundedBorder)

            List(filteredEntries, id: \.relativePath) { entry in
                HStack {
                    Toggle(isOn: binding(for: entry.relativePath)) { EmptyView() }
                        .labelsHidden()
                    VStack(alignment: .leading) {
                        Text((entry.relativePath as NSString).lastPathComponent)
                        Text(entry.relativePath)
                            .font(PathAtlasDesign.Typography.mono)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Text(ByteFormatting.string(for: entry.size))
                        .font(PathAtlasDesign.Typography.caption)
                }
            }

            HStack {
                Button("Restore entire version…") {
                    onRestoreSelection(nil, true)
                }
                .buttonStyle(.borderedProminent)
                Button("Restore selection…") {
                    onRestoreSelection(selected, false)
                }
                .disabled(selected.isEmpty)
            }
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 560, minHeight: 480)
    }

    private var filteredEntries: [BackupManifestEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.relativePath.localizedCaseInsensitiveContains(q) }
    }

    private func binding(for path: String) -> Binding<Bool> {
        Binding(
            get: { selected.contains(path) },
            set: { on in
                if on { selected.insert(path) } else { selected.remove(path) }
            }
        )
    }
}

struct HistoryRestoreConfirmationSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss

    let profile: BackupProfile
    let detail: BackupVersionDetail
    let selectedPaths: Set<String>?
    let restoreEntireVersion: Bool

    @State private var confirmed = false
    @State private var verify = false
    @State private var conflict: BackupRestoreConflictPolicy = .skip
    @State private var destinationPath: String = ""
    @State private var resultMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Restore from archive")
                .font(PathAtlasDesign.Typography.title)

            Text("Files are copied to a new folder you choose. Nothing is overwritten unless you select Replace existing.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)

            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                    Text("Version \(detail.version) — \(detail.sourceDisplayName)")
                    Text(restoreEntireVersion ? "Restore entire version" : "Restore \(selectedPaths?.count ?? 0) selected path(s)")
                    Text(detail.restorability.summary)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                TextField("Restore destination", text: $destinationPath)
                    .textFieldStyle(.roundedBorder)
                Button("Choose…") { pickDestination() }
            }

            Picker("If file exists", selection: $conflict) {
                Text("Skip").tag(BackupRestoreConflictPolicy.skip)
                Text("Replace").tag(BackupRestoreConflictPolicy.replace)
            }
            .pickerStyle(.segmented)

            Toggle("Verify SHA-256 when catalog includes digests", isOn: $verify)
            Toggle("I understand this copies files to the destination I chose", isOn: $confirmed)

            if let resultMessage {
                Text(resultMessage)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Start restore") {
                    Task { await runRestore() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!confirmed || destinationPath.isEmpty)
            }
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 520, minHeight: 420)
    }

    private func pickDestination() {
        guard let url = FolderPickerService.pickDestinationFolder(title: "Choose restore destination") else { return }
        destinationPath = PathUtilities.standardizedPath(for: url)
    }

    private func runRestore() async {
        let dest = URL(fileURLWithPath: destinationPath, isDirectory: true)
        let result = await workspaceModel.runConfirmedHistoryRestore(
            profile: profile,
            sourceKey: detail.sourceKey,
            version: detail.version,
            destinationFolder: dest,
            selectedRelativePaths: selectedPaths,
            restoreEntireVersion: restoreEntireVersion,
            conflict: conflict,
            verifySHA256: verify
        )
        if let summary = result.summary {
            resultMessage = "Restored \(summary.copiedFiles) file(s), skipped \(summary.skippedFiles), failed \(summary.failedFiles)."
        } else if let message = result.error {
            resultMessage = message
        }
    }
}