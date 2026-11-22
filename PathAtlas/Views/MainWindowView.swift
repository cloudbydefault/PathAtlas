import SwiftUI

struct MainWindowView: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @Binding var showAbout: Bool
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(showAbout: Binding<Bool> = .constant(false)) {
        _showAbout = showAbout
    }

    var body: some View {
        @Bindable var workspaceModel = workspaceModel

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                selectedSection: $workspaceModel.selectedSection,
                selectedRootID: $workspaceModel.selectedRootID
            )
            .navigationSplitViewColumnWidth(
                min: WindowLayoutPolicy.sidebarMinWidth,
                ideal: WindowLayoutPolicy.sidebarIdealWidth,
                max: WindowLayoutPolicy.sidebarMaxWidth
            )
        } detail: {
            NavigationStack {
                sectionContent
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                    .background(PAContentBackground())
                    .navigationTitle(workspaceModel.selectedSection.title)
                    .toolbar { mainToolbar }
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .inspector(isPresented: inspectorBinding) {
                if workspaceModel.inspectorContentAllowed {
                    ItemInspectorView()
                        .inspectorColumnWidth(
                            min: WindowLayoutPolicy.inspectorMinWidth,
                            ideal: WindowLayoutPolicy.inspectorIdealWidth,
                            max: WindowLayoutPolicy.inspectorMaxWidth
                        )
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .background(WindowSizeClampView())
        .sheet(isPresented: $showAbout) {
            AboutPathAtlasView()
        }
        .onChange(of: workspaceModel.selectedSection) { _, _ in
            workspaceModel.applyInspectorPolicy()
            #if DEBUG
            WindowLayoutDiagnostics.logFrame(NSApp.keyWindow, tag: "section-\(workspaceModel.selectedSection.title)")
            #endif
        }
        .onAppear {
            workspaceModel.applyInspectorPolicy()
        }
    }

    private var inspectorBinding: Binding<Bool> {
        Binding(
            get: {
                workspaceModel.inspectorContentAllowed && workspaceModel.inspectorPresented
            },
            set: { workspaceModel.setInspectorPresented($0) }
        )
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch workspaceModel.selectedSection {
        case .dashboard:
            DashboardHomeView()
        case .backupSync:
            BackupSyncView(studio: workspaceModel.backupStudio)
        case .explorer:
            ExplorerView()
        case .storage:
            StorageManagerView()
        case .historyReports:
            HistoryReportsHubView()
        case .fileTypes:
            FileTypesView()
        case .intelligence:
            IntelligenceView()
        }
    }

    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                let urls = FolderPickerService.pickFilesAndFolders()
                workspaceModel.addURLsFromOpenPanel(urls)
            } label: {
                Label("Add", systemImage: "plus")
            }
            .help("Add folders or files")

            if workspaceModel.selectedSection == .explorer {
                Button {
                    workspaceModel.setInspectorPresented(!workspaceModel.inspectorPresented)
                } label: {
                    Label(
                        "Inspector",
                        systemImage: workspaceModel.inspectorPresented ? "sidebar.trailing" : "sidebar.right"
                    )
                }
                .help("Show or hide the Explorer inspector")
                .disabled(workspaceModel.selectedIndexedNode == nil)
            }
        }
    }
}