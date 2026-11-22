import AppKit

/// Ensures the running app shows the bundled `AppIcon.icns` in the Dock and app switcher.
///
/// Unsigned or ad-hoc Debug builds often leave `NSApplication.applicationIconImage` as a generic
/// template even when `AppIcon.icns` and `Assets.car` are correct. Loading the bundled `.icns`
/// directly avoids `NSWorkspace.icon(forFile:)`, which can return stale placeholder artwork.
enum AppIconRegistration {
    static func applyBundledApplicationIcon() {
        guard !PathAtlasTestRuntime.isUnitTestHost else { return }
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let image = NSImage(contentsOf: url),
              !image.representations.isEmpty else {
            return
        }
        let maxPixels = image.representations.map { Int($0.pixelsWide) }.max() ?? 0
        guard maxPixels >= 128 else { return }

        let currentMax = NSApp.applicationIconImage?
            .representations
            .map { Int($0.pixelsWide) }
            .max() ?? 0

        // Replace generic runtime icons (common for unsigned local builds).
        if currentMax < 256 || image.representations.count > (NSApp.applicationIconImage?.representations.count ?? 0) {
            NSApp.applicationIconImage = image
        }
    }
}