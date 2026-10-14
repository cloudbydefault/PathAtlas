import AppKit
import UniformTypeIdentifiers

enum FolderPickerService {
    @MainActor
    static func pickFilesAndFolders() -> [URL] {
        let panel = NSOpenPanel()
        panel.title = "Add to PathAtlas"
        panel.message = "Choose folders or files to analyze. PathAtlas never modifies your files."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            return panel.urls
        }
        return []
    }
}
