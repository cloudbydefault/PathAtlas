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

    @MainActor
    static func pickDestinationFolder(title: String = "Choose Destination") -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = "Choose where PathAtlas should write backup files. The source is never modified."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.urls.first {
            return url
        }
        return nil
    }
}
