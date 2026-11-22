import AppKit
import SwiftUI

private final class PathAtlasAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        AppIconRegistration.applyBundledApplicationIcon()
    }
}

@main
struct PathAtlasApp: App {
    @NSApplicationDelegateAdaptor(PathAtlasAppDelegate.self) private var appDelegate
    @State private var workspaceModel = WorkspaceModel()
    @State private var showAbout = false

    var body: some Scene {
        WindowGroup {
            if PathAtlasTestRuntime.isUnitTestHost {
                UnitTestHostPlaceholderView()
            } else {
                MainWindowView(showAbout: $showAbout)
                    .environment(workspaceModel)
                    .frame(
                        minWidth: WindowLayoutPolicy.contentMinWidth,
                        minHeight: WindowLayoutPolicy.contentMinHeight
                    )
                    .onAppear(perform: recordLaunchVerification)
            }
        }
        .commands {
            if !PathAtlasTestRuntime.isUnitTestHost {
                PathAtlasCommands(workspaceModel: workspaceModel, showAbout: { showAbout = true })
            }
        }
        .defaultSize(
            width: WindowLayoutPolicy.defaultContentWidth,
            height: WindowLayoutPolicy.defaultContentHeight
        )
        .windowResizability(.automatic)
    }

    private func recordLaunchVerification() {
        #if DEBUG
        if !PathAtlasTestRuntime.isUnitTestHost {
            writeLaunchVerificationLog()
        }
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

/// XCTest loads unit tests into PathAtlas.app (TEST_HOST). Hide the placeholder window immediately.
private struct UnitTestHostPlaceholderView: View {
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
            .background(UnitTestHostWindowSuppressor())
    }
}

private struct UnitTestHostWindowSuppressor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
            for window in NSApp.windows {
                window.setIsVisible(false)
                window.orderOut(nil)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            for window in NSApp.windows where window.isVisible {
                window.setIsVisible(false)
                window.orderOut(nil)
            }
        }
    }
}
