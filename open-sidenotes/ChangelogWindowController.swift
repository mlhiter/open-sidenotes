import Cocoa
import SwiftUI

private final class ChangelogWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        close()
    }
}

class ChangelogWindowController: NSWindowController {
    init() {
        let window = ChangelogWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 620),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = ""
        window.titlebarAppearsTransparent = true
        window.backgroundColor = AppTheme.windowBackground
        window.level = .normal
        window.hasShadow = true
        window.minSize = NSSize(width: 440, height: 460)
        window.center()
        window.isMovableByWindowBackground = false

        super.init(window: window)

        let hostingView = NSHostingView(rootView: ChangelogView())
        hostingView.frame = NSRect(x: 0, y: 0, width: 560, height: 620)
        hostingView.wantsLayer = true
        window.contentView = hostingView
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @MainActor
    func show() {
        ChangelogStore.shared.markLatestAsSeen()

        guard let window = window else {
            return
        }

        if !window.isVisible {
            window.center()
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
