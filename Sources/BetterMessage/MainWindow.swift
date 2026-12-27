import AppKit

/// The app's only window. Closing it hides it, so the page stays loaded and messages keep arriving.
@MainActor
class MainWindow: NSWindow, NSWindowDelegate {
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
    private let page: NSView
    private let composer: PrivateComposer
    private var hidesAfterFullScreen = false
    private var returnsWithApp = false
    /// Whether the user has just clicked or pressed a key.
    var isHandlingEvent = false

    init(page: NSView, composer: PrivateComposer) {
        self.page = page
        self.composer = composer
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        title = "Better Message"
        contentView = NSView()
        let column = NSStackView(views: [page, composer])
        column.orientation = .vertical
        column.spacing = 0
        for view in [column, problem] {
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = contentView!.bounds
            view.autoresizingMask = [.width, .height]
            contentView!.addSubview(view)
        }
        for view in [page, composer] { view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true }
        initialFirstResponder = page
        // Tab moves between the page and the private composer.
        autorecalculatesKeyViewLoop = true
        // macOS saves the state of its windows to disk. Nothing from the private composer may end up there.
        isRestorable = false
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

    // MARK: Keyboard focus

    // The user comes back. The window counts as in use only after the last of these, and the order varies.
    func windowDidBecomeKey(_ notification: Notification) { composer.letFacebookRead() }
    func windowDidChangeOcclusionState(_ notification: Notification) { composer.letFacebookRead() }
    func appDidBecomeActive() { composer.letFacebookRead() }

    override func sendEvent(_ event: NSEvent) {
        isHandlingEvent = true
        super.sendEvent(event)
        isHandlingEvent = false
    }

    /// Whenever a script on the page moves the focus into a text field, WebKit takes the keyboard for the page. It
    /// must not do that while the user is in the private composer, unless the user clicked the page.
    @discardableResult
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        if responder === page, firstResponder === composer.field, !isHandlingEvent { return false }
        return super.makeFirstResponder(responder)
    }

    func giveFocusToPage() { super.makeFirstResponder(page) }

    // MARK: Files

    /// Lets the user choose files to send. The page can read these files and no others.
    func chooseFiles(allowsSeveral: Bool, allowsFolders: Bool) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = allowsSeveral
        panel.canChooseDirectories = allowsFolders
        return await panel.beginSheetModal(for: self) == .OK ? panel.urls : nil
    }

    // MARK: Closing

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

    /// macOS lets the window keep the keyboard while the app is hidden (Cmd+H). Facebook would think that the user is
    /// still reading, and mark new messages in the open chat as seen. A closed window does not have the keyboard.
    /// A window in full screen has to stay, see `windowShouldClose`.
    func appWillHide() {
        guard isVisible, attachedSheet == nil, !styleMask.contains(.fullScreen) else { return }
        returnsWithApp = true
        orderOut(nil)
    }

    func appDidUnhide() {
        guard returnsWithApp else { return }
        returnsWithApp = false
        makeKeyAndOrderFront(nil)
    }
}
