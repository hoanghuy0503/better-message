import AppKit

/// The app's only window. Closing it hides it, so the page stays loaded and messages keep arriving.
@MainActor
final class MainWindow: NSWindow, NSWindowDelegate {
    /// Called when the window has been closed.
    var onClose: () -> Void = {}
    let notice = NoticeBar()
    let problem = ProblemView()
    /// Nobody handles this in the window, so it reaches the app delegate.
    let callButton = NSButton(
        title: localized("Call in Browser"),
        image: NSImage(systemSymbolName: "phone.arrow.up.right", accessibilityDescription: nil) ?? NSImage(),
        target: nil, action: #selector(AppDelegate.callInBrowser)
    )
    private var hidesAfterFullScreen = false

    init(content: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        title = "Better Message"
        contentView = NSView()
        for view in [content, problem] {
            view.frame = contentView!.bounds
            view.autoresizingMask = [.width, .height]
            contentView!.addSubview(view)
        }
        initialFirstResponder = content
        isReleasedWhenClosed = false
        tabbingMode = .disallowed
        delegate = self
        addTitlebarAccessoryViewController(notice)
        addCallButton()
        center()
        setFrameAutosaveName("MainWindow")
    }

    private func addCallButton() {
        callButton.bezelStyle = .accessoryBarAction
        callButton.controlSize = .small
        callButton.toolTip = localized("Opens this chat in your browser, where calls work") + " (⇧⌘C)"

        let row = NSStackView(views: [callButton])
        row.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 8)
        row.frame.size = row.fittingSize
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .trailing
        accessory.view = row
        addTitlebarAccessoryViewController(accessory)
    }

    /// Makes room for a page of this size. See `PageZoom`.
    func setMinWidth(_ width: Double) {
        contentMinSize = NSSize(width: width, height: 500)
        guard !styleMask.contains(.fullScreen), let size = contentView?.frame.size, size.width < width else { return }
        var frame = frame
        frame.size.width += width - size.width
        if let screen = screen?.visibleFrame { frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width)) }
        setFrame(frame, display: true)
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
