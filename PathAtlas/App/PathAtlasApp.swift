import SwiftUI

@main
struct PathAtlasApp: App {
    @State private var workspaceModel = WorkspaceModel()
    @State private var showAbout = false

    var body: some Scene {
        WindowGroup {
            MainWindowView(showAbout: $showAbout)
                .environment(workspaceModel)
                .frame(
                    minWidth: WindowLayoutPolicy.contentMinWidth,
                    minHeight: WindowLayoutPolicy.contentMinHeight
                )
                .onAppear(perform: recordLaunchVerification)
        }
        .commands {
            PathAtlasCommands(workspaceModel: workspaceModel, showAbout: { showAbout = true })
        }
        .defaultSize(
            width: WindowLayoutPolicy.defaultContentWidth,
            height: WindowLayoutPolicy.defaultContentHeight
        )
        .windowResizability(.automatic)
    }

    private func recordLaunchVerification() {
        #if DEBUG
        writeLaunchVerificationLog()
        #endif
        if ProcessInfo.processInfo.environment["PATHATLAS_PRINT_BUILD_INFO"] == "1" {
            fputs("PathAtlas buildIdentifier=\(BuildInfo.buildIdentifier)\n", stderr)
        }
    }

    #if DEBUG
    private func writeLaunchVerificationLog() {
        do {
            let base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let folder = base.appendingPathComponent("PathAtlas", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let logURL = folder.appendingPathComponent("last-launch.log")
            let bundlePath = Bundle.main.bundlePath
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let body = """
            buildIdentifier=\(BuildInfo.buildIdentifier)
            marketingVersion=\(BuildInfo.marketingVersion)
            buildNumber=\(BuildInfo.buildNumber)
            bundlePath=\(bundlePath)
            timestamp=\(timestamp)

            """
            try body.write(to: logURL, atomically: true, encoding: .utf8)
        } catch {
            // Non-fatal; About panel still exposes BuildInfo.
        }
    }
    #endif
}
