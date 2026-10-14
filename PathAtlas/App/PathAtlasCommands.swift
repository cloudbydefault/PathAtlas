import SwiftUI

struct PathAtlasCommands: Commands {
    @Bindable var workspaceModel: WorkspaceModel
    var showAbout: () -> Void

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About PathAtlas") {
                showAbout()
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("Add Folders or Files…") {
                let urls = FolderPickerService.pickFilesAndFolders()
                workspaceModel.addURLsFromOpenPanel(urls)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandMenu("Scan") {
            Button("Rescan Selected Root") {
                workspaceModel.rescanSelectedRoot()
            }
            .disabled(workspaceModel.selectedRoot == nil)

            Button("Cancel Scan") {
                workspaceModel.cancelScanForSelectedRoot()
            }
            .disabled(workspaceModel.selectedRoot?.scanPhase.isActive != true)
        }

        CommandMenu("Item") {
            Button("Copy Path") {
                if let path = workspaceModel.selectedIndexedNode?.absolutePath {
                    ClipboardService.copyText(path)
                } else if let path = workspaceModel.selectedRoot?.resolvedPath {
                    ClipboardService.copyText(path)
                }
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])

            Button("Reveal in Finder") {
                if let path = workspaceModel.selectedIndexedNode?.absolutePath {
                    FinderRevealService.reveal(path: path)
                } else if let path = workspaceModel.selectedRoot?.resolvedPath {
                    FinderRevealService.reveal(path: path)
                }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Button("Quick Look") {
                if let path = workspaceModel.selectedIndexedNode?.absolutePath {
                    QuickLookService.preview(path: path)
                }
            }
            .keyboardShortcut("y", modifiers: [.command, .shift])
            .disabled(workspaceModel.selectedIndexedNode?.kind != .file)
        }
    }
}
