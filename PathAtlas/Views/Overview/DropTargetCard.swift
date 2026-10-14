import SwiftUI
import UniformTypeIdentifiers

struct DropTargetCard: View {
    var compact: Bool = false
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: PathAtlasDesign.Spacing.md) {
            if !compact {
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(PathAtlasDesign.accent)
                    .symbolRenderingMode(.hierarchical)
            }

            Text(compact ? "Drop more folders or files" : "Drop folders or files here")
                .font(compact ? PathAtlasDesign.Typography.headline : PathAtlasDesign.Typography.title)

            if !compact {
                Text("PathAtlas inventories metadata locally. Nothing is uploaded and nothing is deleted.")
                    .font(PathAtlasDesign.Typography.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            Button("Choose Folders or Files…") {
                let urls = FolderPickerService.pickFilesAndFolders()
                workspaceModel.addURLsFromOpenPanel(urls)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }
        .padding(compact ? PathAtlasDesign.Spacing.md : PathAtlasDesign.Spacing.xxl)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.lg, style: .continuous)
                .fill(.background.secondary)
                .overlay {
                    RoundedRectangle(cornerRadius: PathAtlasDesign.Radius.lg, style: .continuous)
                        .strokeBorder(
                            isTargeted ? PathAtlasDesign.accent : Color.secondary.opacity(0.25),
                            style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: compact ? [6, 4] : [])
                        )
                }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(compact ? "Drop zone for additional paths" : "Drop zone to add folders or files")
        .accessibilityAddTraits(.isButton)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var collected = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                collected = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let nsurl = item as? URL {
                        url = nsurl
                    } else {
                        url = nil
                    }
                    if let url {
                        Task { @MainActor in
                            workspaceModel.addURL(url)
                        }
                    }
                }
            }
        }
        return collected
    }
}
