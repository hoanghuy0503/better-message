import AppKit
import BetterMessageCore
import FacebookPage

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let page = ChatPage()
    private lazy var window = MainWindow(content: page.webView)
    private lazy var notifier = UserNotifier(onClick: { [weak self] in self?.open($0) })
    private lazy var watcher = MessageWatcher(
        page: page,
        isWatching: { [weak self] in self?.window.isInUse ?? false },
        onAlert: { [weak self] in self?.notifier.show($0) },
        onUnreadCount: { NSApp.dockTile.badgeLabel = $0 > 0 ? String($0) : nil }
    )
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
        window.onClose = { [page] in page.showNewestChats() }
        page.hidesTopBar = !Preferences.showsTopBar
        if page.webView.url == nil { page.loadMessages() }
        window.show()
        Task {
            guard await !notifier.requestPermission(), !Preferences.skipsNotificationReminder else { return }
            await notifier.explainTurnedOff(in: window, isReminder: true)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func open(_ target: MessageAlert.Target?) {
        window.show()
        switch target {
        case .thread(let thread): Task { await page.open(thread) }
        case .pageNotification(let id): page.clickPageNotification(id: id)
        case nil: break
        }
    }

    // MARK: Menu actions

    @objc func toggleMessagePreviews() { Preferences.hidesMessagePreviews.toggle() }
    @objc func toggleWebInspector() { page.webView.isInspectable.toggle() }

    @objc func toggleTopBar() {
        Preferences.showsTopBar.toggle()
        page.hidesTopBar = !Preferences.showsTopBar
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
}

extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleMessagePreviews): item.state = Preferences.hidesMessagePreviews ? .on : .off
        case #selector(toggleTopBar): item.state = Preferences.showsTopBar ? .on : .off
        case #selector(toggleWebInspector): item.state = page.webView.isInspectable ? .on : .off
        default: break
        }
        return true
    }
}
