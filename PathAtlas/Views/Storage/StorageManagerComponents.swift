import SwiftUI

struct StorageSegmentedNav: View {
    @Binding var panel: StoragePanel

    var body: some View {
        Picker("Storage section", selection: $panel) {
            ForEach(StoragePanel.allCases) { p in
                Text(p.title).tag(p)
            }
        }
        .pickerStyle(.segmented)
    }
}

struct StorageDisclaimerFooter: View {
    let disclaimers: [String]

    var body: some View {
        if !disclaimers.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(disclaimers, id: \.self) { line in
                    Label(line, systemImage: "info.circle")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct StoragePartialListBadge: View {
    let meta: StorageListMeta

    var body: some View {
        if meta.isPartialList, let explanation = meta.partialExplanation {
            Text(explanation)
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct StorageIndexedItemRow: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    let item: StorageIndexedItem
    var selectable: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: PathAtlasDesign.Spacing.sm) {
            if selectable {
                Toggle(isOn: selectionBinding) {
                    EmptyView()
                }
                .toggleStyle(.checkbox)
                .labelsHidden()
            }

            Image(systemName: icon)
                .foregroundStyle(PathAtlasDesign.accent)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(PathAtlasDesign.Typography.headline)
                    .lineLimit(2)
                Text(item.relativePath)
                    .font(PathAtlasDesign.Typography.mono)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: PathAtlasDesign.Spacing.sm) {
                    Text("Logical \(ByteFormatting.string(for: item.logicalSize))")
                    Text("On disk \(ByteFormatting.string(for: item.allocatedSize))")
                        .foregroundStyle(.secondary)
                }
                .font(PathAtlasDesign.Typography.caption)
            }

            Spacer()

            Menu {
                Button("Show details") { workspaceModel.storage.detailItemID = item.id }
                Button("Open in Explorer") { Task { await workspaceModel.openStorageItemInExplorer(item) } }
                Button("Reveal in Finder") { FinderRevealService.reveal(path: item.absolutePath) }
                if item.kind == .file {
                    Button("Quick Look") { QuickLookService.preview(path: item.absolutePath) }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
        }
        .padding(.vertical, PathAtlasDesign.Spacing.xs)
        .contentShape(Rectangle())
        .onTapGesture {
            workspaceModel.storage.detailItemID = item.id
        }
    }

    private var selectionBinding: Binding<Bool> {
        Binding(
            get: { workspaceModel.storage.selectedItemIDs.contains(item.id) },
            set: { on in
                if on { workspaceModel.storage.selectedItemIDs.insert(item.id) }
                else { workspaceModel.storage.selectedItemIDs.remove(item.id) }
            }
        )
    }

    private var icon: String {
        switch item.kind {
        case .file: "doc.fill"
        case .directory: "folder.fill"
        case .package: "app.fill"
        case .symlink: "link"
        }
    }
}

struct StorageItemDetailSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss
    let item: StorageIndexedItem

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            HStack {
                Text(item.name)
                    .font(PathAtlasDesign.Typography.title)
                Spacer()
                Button("Done") { dismiss() }
            }

            PACard {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                    LabeledContent("Kind", value: kindLabel)
                    LabeledContent("Logical size", value: ByteFormatting.string(for: item.logicalSize))
                    LabeledContent("Allocated size", value: ByteFormatting.string(for: item.allocatedSize))
                    if let date = item.modificationDate {
                        LabeledContent("Modified") {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                        }
                    }
                    LabeledContent("Path") {
                        Text(item.relativePath)
                            .font(PathAtlasDesign.Typography.mono)
                            .textSelection(.enabled)
                    }
                }
            }

            if let evidence = workspaceModel.storageBackupEvidence(for: item) {
                PACard {
                    VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.xs) {
                        Label("Archive evidence", systemImage: "externaldrive.fill.badge.checkmark")
                            .font(PathAtlasDesign.Typography.headline)
                        Text(evidence.summaryLine)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text("Moving to Trash frees an unpredictable amount of space on APFS. Logical size is an estimate only.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Open in Explorer") {
                    dismiss()
                    Task { await workspaceModel.openStorageItemInExplorer(item) }
                }
                Button("Reveal in Finder") {
                    FinderRevealService.reveal(path: item.absolutePath)
                }
                if item.kind == .file {
                    Button("Quick Look") { QuickLookService.preview(path: item.absolutePath) }
                }
            }

            Spacer()
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 440, minHeight: 360)
    }

    private var kindLabel: String {
        switch item.kind {
        case .file: "File"
        case .directory: "Folder"
        case .package: "Application bundle"
        case .symlink: "Symbolic link"
        }
    }
}

struct StorageCleanupConfirmationSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss
    let items: [StorageIndexedItem]
    @State private var confirmed = false
    @State private var phase: Phase = .review
    @State private var errors: [StorageCleanupError] = []
    @State private var outcome: StorageCleanupOutcome?

    enum Phase { case review, working, done }

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            Text("Move to Trash")
                .font(PathAtlasDesign.Typography.title)

            Text("Only the selected items move to the Trash — never permanent deletion. Parent folders are not affected unless you explicitly selected them.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)

            List(items) { item in
                VStack(alignment: .leading) {
                    Text(item.name)
                    Text(item.absolutePath)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("Estimated logical size: \(ByteFormatting.string(for: item.logicalSize))")
                        .font(PathAtlasDesign.Typography.caption)
                }
            }
            .frame(minHeight: 160, maxHeight: 220)

            Toggle("I understand these items will move to the Trash", isOn: $confirmed)

            if !errors.isEmpty {
                ForEach(errors.indices, id: \.self) { i in
                    Text(errors[i].localizedDescription)
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.red)
                }
            }

            if let outcome {
                Text("Moved \(outcome.moved.count) item(s). Estimated logical total \(ByteFormatting.string(for: outcome.logicalBytesEstimated)). Freed disk space may differ.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                if !outcome.failures.isEmpty {
                    Text("\(outcome.failures.count) item(s) could not be moved.")
                        .foregroundStyle(.orange)
                }
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(phase == .done ? "Close" : "Move to Trash") {
                    if phase == .done {
                        dismiss()
                    } else {
                        Task { await runTrash() }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!confirmed && phase != .done)
                .tint(.red)
            }
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 520, minHeight: 480)
    }

    private func runTrash() async {
        phase = .working
        errors = []
        let result = await workspaceModel.performStorageCleanup(items: items)
        switch result {
        case .completed(let value):
            outcome = value
            phase = .done
        case .blocked(let list):
            errors = list
            phase = .review
        }
    }
}

enum StorageViewSorting {
    static func sortedItems(_ items: [StorageIndexedItem], order: StorageSortOrder) -> [StorageIndexedItem] {
        switch order {
        case .sizeDescending:
            return items.sorted { $0.logicalSize > $1.logicalSize }
        case .sizeAscending:
            return items.sorted { $0.logicalSize < $1.logicalSize }
        case .nameAscending:
            return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .modifiedDescending:
            return items.sorted {
                ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast)
            }
        }
    }

    static func filterItems(_ items: [StorageIndexedItem], query: String) -> [StorageIndexedItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.name.localizedCaseInsensitiveContains(q)
                || $0.relativePath.localizedCaseInsensitiveContains(q)
        }
    }
}