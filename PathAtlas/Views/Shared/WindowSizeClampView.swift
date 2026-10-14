import AppKit
import SwiftUI

/// Applies stable min content size to the host window without tying size to scrollable content.
struct WindowSizeClampView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.isHidden = true
        DispatchQueue.main.async {
            applyPolicy(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private func applyPolicy(to window: NSWindow?) {
        guard let window else { return }
        let min = NSSize(
            width: WindowLayoutPolicy.contentMinWidth,
            height: WindowLayoutPolicy.contentMinHeight
        )
        if window.contentMinSize != min {
            window.contentMinSize = min
        }
        window.contentResizeIncrements = NSSize(width: 1, height: 1)
    }
}

#if DEBUG
enum WindowLayoutDiagnostics {
    static func logFrame(_ window: NSWindow?, tag: String) {
        guard let window else { return }
        let frame = window.frame
        let content = window.contentLayoutRect
        let line = "layout[\(tag)] frame=\(Int(frame.width))x\(Int(frame.height)) content=\(Int(content.width))x\(Int(content.height))\n"
        fputs(line, stderr)
    }
}
#endif
