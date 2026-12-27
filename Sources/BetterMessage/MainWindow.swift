import AppKit

/// The app's only window. Closing it hides it, so the page stays loaded and messages keep arriving.
@MainActor
final class MainWindow: NSWindow, NSWindowDelegate {
    /// Called when the window has been closed.
    var onClose: () -> Void = {}
    let notice = NoticeBar()
    private var hidesAfterFullScreen = false

    init(content: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        title = "Better Message"
        contentView = content
        initialFirstResponder = content
        // At about 600 points Facebook shrinks the chat list to pictures only, and then there is no
        // text left to notice new messages by.
        contentMinSize = NSSize(width: 900, height: 500)
        isReleasedWhenClosed = false
        tabbingMode = .disallowed
        delegate = self
        addTitlebarAccessoryViewController(notice)
        center()
        setFrameAutosaveName("MainWindow")
    }

    /// Whether the user is looking at the window right now.
    var isInUse: Bool { NSApp.isActive && isKeyWindow && occlusionState.contains(.visible) }

    func show() {
        makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// Lets the user choose files to send. The page can read these files and no others.
    func chooseFiles(allowsSeveral: Bool, allowsFolders: Bool) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = allowsSeveral
        panel.canChooseDirectories = allowsFolders
        return await panel.beginSheetModal(for: self) == .OK ? panel.urls : nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if styleMask.contains(.fullScreen) {
            // Hiding a full-screen window directly would leave an empty black space behind.
            hidesAfterFullScreen = true
            toggleFullScreen(nil)
        } else {
            hide()
        }
        return false
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        guard hidesAfterFullScreen else { return }
        hidesAfterFullScreen = false
        hide()
    }

    private func hide() {
        orderOut(nil)
        onClose()
    }
}
