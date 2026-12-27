import AppKit
import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

/// The app's real web view showing an invented page. Nothing is ever loaded from the network.
@MainActor
final class TestPage: NSObject, WKNavigationDelegate {
    let page: ChatPage
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: .titled, backing: .buffered, defer: false)
    var rows: [ChatRow] = []
    var isAtTop: Bool?
    var reports = 0
    var notifications: [PageNotification] = []
    /// Addresses handed to the browser.
    var browser: [String] = []
    /// Addresses the app let the page go to. The load itself is always stopped.
    var loads: [String] = []
    /// Files the app started to download. Nothing is really downloaded, except from the page itself.
    var downloads: [String] = []
    private var isShowing = false

    static let messages: String = {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/messages.html")
        return try! String(contentsOf: file, encoding: .utf8)
    }()

    init(
        address: String = "https://www.facebook.com/messages/", html: String = messages, hidesTopBar: Bool = true,
        hidesTyping: Bool = false, downloadsFolder: URL = .temporaryDirectory
    ) async throws {
        _ = NSApplication.shared
        page = ChatPage(
            dataStore: .nonPersistent(), downloadsFolder: downloadsFolder,
            unfinishedFolder: .temporaryDirectory.appending(path: "BetterMessageTests-\(UUID().uuidString)")
        )
        super.init()
        window.isReleasedWhenClosed = false
        window.contentView = page.webView
        page.webView.navigationDelegate = self
        page.hidesTopBar = hidesTopBar
        page.hidesTyping = hidesTyping
        page.onChatList = { [weak self] in self?.rows = $0; self?.isAtTop = $1; self?.reports += 1 }
        page.onPageNotification = { [weak self] in self?.notifications.append($0) }
        page.onExternalLink = { [weak self] in self?.browser.append($0.absoluteString) }
        page.startDownload = { [weak self] in self?.downloads.append($0.absoluteString) }

        try await load(address: address, html: html)
    }

    /// Replaces the document, like a reload.
    func load(address: String, html: String = messages) async throws {
        isShowing = false
        page.webView.loadHTMLString(html, baseURL: URL(string: address)!)
        try await waitUntil { self.isShowing }
    }

    /// The page answers whatever is not answered here.
    override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || page.responds(to: selector) }
    override func forwardingTarget(for selector: Selector!) -> Any? { page }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { isShowing = true }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard isShowing else { return .allow }
        let policy = await page.webView(webView, decidePolicyFor: action)
        guard policy == .allow, action.targetFrame?.isMainFrame == true else { return policy }
        loads.append(action.request.url!.absoluteString)
        return .cancel
    }

    /// Runs a script the way the page itself would, unless another world is given.
    @discardableResult
    func run(_ script: String, in world: WKContentWorld = .page) async throws -> Any? {
        try await page.webView.evaluateJavaScript(script, in: nil, contentWorld: world)
    }

    /// Shows these chats and waits until the app has been told about them.
    func show(_ chats: String) async throws {
        await withCheckedContinuation { continuation in
            page.webView.evaluateJavaScript("show([\(chats)]); 0", in: nil, in: .page) { _ in
                // Whatever the page reported before the change has arrived before this answer.
                self.rows = []
                continuation.resume()
            }
        }
        try await waitUntil { !self.rows.isEmpty }
    }

    /// Clicks an element with the mouse, like a person. Scripts can tell the difference.
    func click(_ selector: String, _ modifiers: NSEvent.ModifierFlags = []) async throws {
        let center = try await run("""
            (() => { const box = document.querySelector(`\(selector)`).getBoundingClientRect();
              return [box.x + box.width / 2, box.y + box.height / 2]; })()
            """) as! [Double]
        let point = page.webView.convert(NSPoint(x: center[0], y: center[1]), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: page.webView.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )!
            type == .leftMouseDown ? page.webView.mouseDown(with: event) : page.webView.mouseUp(with: event)
        }
    }

    /// The invented editor takes Enter only a moment after the text, like Facebook's.
    func waitUntilReadyToSend() async throws {
        try await waitUntil { await (try? self.run("document.querySelector('[aria-label=\"Press Enter to send\"]') !== null")) as? Bool == true }
    }

    /// Tests also have to pass on slow computers. A fixed time is only good for things that must not happen.
    func waitUntil(
        timeout: Duration = .seconds(20), file: StaticString = #filePath, line: UInt = #line,
        _ condition: @MainActor () async -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while await !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("Timed out", file: file, line: line) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
