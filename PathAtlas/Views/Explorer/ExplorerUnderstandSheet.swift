import SwiftUI

struct ExplorerUnderstandSheet: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Environment(\.dismiss) private var dismiss
    let rootID: UUID
    @State private var rootNode: IndexedNodeRow?
    @State private var showDeepScanSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
            HStack {
                Text("Understand This Folder")
                    .font(PathAtlasDesign.Typography.title)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Text("Structural analysis uses indexed metadata only. Deep Scan and “Explain with AI” read selected file contents on your Mac when you start them explicitly — nothing is sent online automatically.")
                .font(PathAtlasDesign.Typography.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.md) {
                    if let rootNode {
                        FolderIntelligenceInspectorSection(node: rootNode, allowsIntelligenceNavigation: false)
                        FolderUnderstandingAISection()
                        HStack {
                            Button("Deep Scan…") { showDeepScanSheet = true }
                                .disabled(workspaceModel.folderIntelligencePhase == .indexNotReady)
                            if case .running = workspaceModel.deepScanPhase {
                                Button("Cancel Deep Scan") { workspaceModel.cancelDeepScan() }
                            }
                        }
                    } else {
                        ProgressView("Loading folder…")
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(PathAtlasDesign.Spacing.lg)
        .frame(minWidth: 520, minHeight: 480)
        .sheet(isPresented: $showDeepScanSheet) {
            DeepScanConsentSheet(isPresented: $showDeepScanSheet)
        }
        .task(id: rootID) {
            rootNode = await workspaceModel.indexedRootNode(for: rootID)
            if let rootNode {
                workspaceModel.selectIndexedNode(rootNode, pushHistory: false, revealInOutline: false)
                workspaceModel.refreshFolderIntelligenceAnalysis()
                workspaceModel.refreshAIModelAvailability()
            }
        }
    }
}