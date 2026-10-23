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
            .inspector(isPresented: $workspaceModel.inspectorPresented) {
                ItemInspectorView()
                    .inspectorColumnWidth(
                        min: WindowLayoutPolicy.inspectorMinWidth,
                        ideal: WindowLayoutPolicy.inspectorIdealWidth,
                        max: WindowLayoutPolicy.inspectorMaxWidth
                    )
            }
        }
        .navigationSplitViewStyle(.balanced)
        .background(WindowSizeClampView())
        .sheet(isPresented: $showAbout) {
            AboutPathAtlasView()
        }
        .onChange(of: workspaceModel.selectedSection) { _, _ in
            #if DEBUG
            WindowLayoutDiagnostics.logFrame(NSApp.keyWindow, tag: "section-\(workspaceModel.selectedSection.title)")
            #endif
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch workspaceModel.selectedSection {
        case .overview:
            OverviewView()
        case .explorer:
            ExplorerView()
        case .fileTypes:
            FileTypesView()
        case .intelligence:
            IntelligenceView()
        case .compare:
            CompareView()
        case .timeline:
            TimelineView()
        case .reports:
            ReportsView()
        default:
            UnavailableSectionView(section: workspaceModel.selectedSection)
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

            Button {
                workspaceModel.inspectorPresented.toggle()
            } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help("Toggle inspector")
        }
    }
}
