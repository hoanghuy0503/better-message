import AppKit
import BetterMessageCore
import FacebookPage

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let page = ChatPage()
    private lazy var composer = PrivateComposer(page: page)
    private lazy var window = MainWindow(page: page.webView, composer: composer)
    private lazy var notifier = UserNotifier(onClick: { [weak self] in self?.open($0) })
    private lazy var watcher = MessageWatcher(
        page: page,
        isWatching: { [weak self] in self?.window.isInUse ?? false },
        onAlert: { [weak self] in self?.notifier.show($0) },
        onUnreadCount: { [weak self] in self?.unreadCount = $0 }
    )
    private var unreadCount = 0 { didSet { updateBadge() } }
    /// Messages cannot arrive right now.
    private var isOutOfOrder = false { didSet { updateBadge() } }
    private var activity: (any NSObjectProtocol)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(for: self)
        // Early enough to receive the click that launched the app.
        _ = notifier
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Without this, macOS slows the app down (App Nap) while its window is closed.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Receiving messages"
        )
        _ = watcher
        page.onExternalLink = { NSWorkspace.shared.open($0) }
        page.onChooseFiles = { [window] in await window.chooseFiles(allowsSeveral: $0, allowsFolders: $1) }
        page.onDownload = { [weak self] in self?.report($0) }
        page.onProblem = { [weak self] in self?.report($0) }
        page.onRefusedCall = { [weak self] in self?.offerCallInBrowser() }
        page.onAddressChange = { [weak self] in
            self?.updateCallButton()
            self?.updateComposer()
        }
        page.onTypingVisibilityChange = { [weak self] in self?.updateComposer() }
        updateCallButton()
        updateComposer()
        window.problem.onRetry = { [page] in page.reload() }
        window.onClose = { [page] in page.showNewestChats() }
        page.hidesTopBar = !Preferences.showsTopBar
        page.hidesTyping = Preferences.hidesTyping
        zoom(to: Preferences.zoom)
        if page.webView.url == nil { page.loadMessages() }
        // Right after a login the user has other things to do. Messages arrive without the window too.
        let isInBackground = LoginItem.hasOpenedApp
        if !isInBackground { window.show() }
        Task {
            guard await !notifier.requestPermission(), !Preferences.skipsNotificationReminder, !isInBackground else { return }
            await notifier.explainTurnedOff(in: window, isReminder: true)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) { window.appDidBecomeActive() }
    func applicationWillHide(_ notification: Notification) { window.appWillHide() }
    func applicationDidUnhide(_ notification: Notification) { window.appDidUnhide() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func open(_ thread: ChatThread?) {
        window.show()
        if let thread { Task { await page.open(thread) } }
    }

    private func updateCallButton() { window.callButton.isEnabled = page.openThread != nil }

    /// Typing is safe in Facebook's own box, unless the page says otherwise. Nothing can be sent while there is no page.
    private func updateComposer() { composer.update(isOn: page.revealsTyping && window.problem.isHidden) }

    private func offerCallInBrowser() {
        window.notice.show(
            localized("Facebook does not allow calls in this app."), for: .seconds(30), button: localized("Call in Browser")
        ) { [weak self] in self?.callInBrowser() }
    }

    private func updateBadge() {
        NSApp.dockTile.badgeLabel = isOutOfOrder ? "!" : unreadCount > 0 ? String(unreadCount) : nil
    }

    private func report(_ problem: PageProblem?) {
        switch problem {
        case .notReloaded(let error):
            window.notice.show(error.localizedDescription, button: localized("Try Again")) { [page] in page.reload() }
            return
        case .unreachable(let error):
            window.problem.show(
                localized("Facebook cannot be reached"),
                error.localizedDescription + "\n" + localized("Better Message connects again by itself as soon as it can.")
            )
        case .crashing:
            window.problem.show(
                localized("The page keeps crashing"), localized("Messages cannot arrive until it works again.")
            )
        case nil:
            window.problem.isHidden = true
        }
        isOutOfOrder = problem != nil
        updateComposer()
    }

    private func report(_ event: DownloadEvent) {
        switch event {
        case .started(let name):
            window.notice.show(String(format: localized("Downloading “%@”…"), name), for: nil)
        case .saved(let file):
            // The real address: inside the sandbox, the Downloads folder is only a link to the user's.
            let file = file.resolvingSymlinksInPath()
            // Makes the Downloads stack in the Dock bounce, like after a download in Safari.
            DistributedNotificationCenter.default().post(
                name: Notification.Name("com.apple.DownloadFileFinished"), object: file.path(percentEncoded: false)
            )
            window.notice.show(
                String(format: localized("“%@” is in your Downloads folder."), file.lastPathComponent),
                button: localized("Show in Finder")
            ) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
        case .failed(let name, let error):
            window.notice.show(
                String(format: localized("“%@” could not be saved. %@"), name, error.localizedDescription), for: .seconds(20)
            )
        }
    }

    // MARK: Menu actions

    @objc func toggleMessagePreviews() { Preferences.hidesMessagePreviews.toggle() }
    @objc func toggleTypingIndicator() {
        Preferences.hidesTyping.toggle()
        page.hidesTyping = Preferences.hidesTyping
    }

    @objc func toggleWebInspector() { page.webView.isInspectable.toggle() }

    @objc func toggleTopBar() {
        Preferences.showsTopBar.toggle()
        page.hidesTopBar = !Preferences.showsTopBar
    }

    @objc func toggleOpenAtLogin() {
        do {
            try LoginItem.toggle()
        } catch {
            window.show()
            NSAlert(error: error).beginSheetModal(for: window)
        }
    }

    /// This setting seems to have no address of its own, so the app can only say where it is.
    @objc func explainActiveStatus() {
        window.show()
        let alert = NSAlert()
        alert.messageText = localized("Facebook controls your Active Status")
        alert.informativeText = [
            localized("To change it, click ••• above your chats, then Preferences → Active Status."),
            localized("Facebook and Messenger each have their own setting, so check the apps on your phone as well. While it is off, you cannot see when others are active."),
        ].joined(separator: "\n\n")
        alert.beginSheetModal(for: window)
    }

    @objc func sendTestNotification() {
        Task {
            guard await !notifier.sendTest() else { return }
            window.show()
            await notifier.explainTurnedOff(in: window, isReminder: false)
        }
    }

    @objc func goToMessages() {
        window.show()
        page.loadMessages()
    }

    /// Opens the current chat in Chrome, or in the default browser if Chrome is not installed.
    @objc func callInBrowser() {
        let url = page.openThread?.url ?? URLPolicy.messagesURL
        if let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
            NSWorkspace.shared.open([url], withApplicationAt: chrome, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func reload() { page.reload() }
    @objc func zoomIn() { zoom(to: largerZoom) }
    @objc func zoomOut() { zoom(to: Preferences.zoom.smaller) }
    @objc func resetZoom() { zoom(to: PageZoom()) }

    private var largerZoom: PageZoom? {
        let screen = window.screen ?? .main
        return Preferences.zoom.larger(screenWidth: Double(screen?.visibleFrame.width ?? 0))
    }

    private func zoom(to zoom: PageZoom?) {
        guard let zoom else { return }
        Preferences.zoom = zoom
        page.webView.pageZoom = zoom.level
        window.setMinWidth(zoom.minWindowWidth)
    }
}

extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleOpenAtLogin): item.state = LoginItem.isOn ? .on : .off
        case #selector(toggleMessagePreviews): item.state = Preferences.hidesMessagePreviews ? .on : .off
        case #selector(toggleTypingIndicator): item.state = Preferences.hidesTyping ? .on : .off
        case #selector(toggleTopBar): item.state = Preferences.showsTopBar ? .on : .off
        case #selector(toggleWebInspector): item.state = page.webView.isInspectable ? .on : .off
        case #selector(callInBrowser): return page.openThread != nil
        case #selector(zoomIn): return largerZoom != nil
        case #selector(zoomOut): return Preferences.zoom.smaller != nil
        case #selector(resetZoom): return Preferences.zoom != PageZoom()
        default: break
        }
        return true
    }
}
