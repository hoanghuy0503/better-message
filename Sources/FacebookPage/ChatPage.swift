import AppKit
import BetterMessageCore
import WebKit

/// The web view showing Facebook's messages page, with the scripts and bridge attached.
@MainActor
public final class ChatPage: NSObject {
    public let webView: WKWebView

    public var onDocumentStart: () -> Void = {}
    public var onChatList: ([ChatRow]) -> Void = { _ in }
    public var onPageNotification: (PageNotification) -> Void = { _ in }

    /// `dataStore` is replaced only by tests. The default one keeps the user logged in.
    public init(dataStore: WKWebsiteDataStore = .default()) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        // Required for messages to arrive while the window is closed. With the default policy,
        // WebKit freezes the page a few seconds after its window goes away.
        configuration.preferences.inactiveSchedulingPolicy = .none

        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: configuration)
        super.init()

        PageScripts.install(in: configuration.userContentController, handler: Bridge(page: self))
        webView.navigationDelegate = self
        webView.uiDelegate = self
    }

    /// The chat in the address bar, if any.
    public var openThread: ChatThread? { webView.url.flatMap(ChatThread.init(url:)) }

    public func loadMessages() {
        webView.load(URLRequest(url: URLPolicy.messagesURL))
    }

    /// Opens a chat after the user clicked its notification.
    ///
    /// Clicking the chat's row is instant because Facebook switches chats without a reload. If the
    /// row is not listed, or the click has no effect, the chat's address is loaded instead.
    public func open(_ thread: ChatThread) async {
        guard openThread != thread else { return }
        var isWaiting = true
        webView.callAsyncJavaScript(
            "return window.betterMessage?.openThread(path) ?? false",
            arguments: ["path": thread.path], in: nil, in: PageScripts.world
        ) { result in
            if (try? result.get()) as? Bool != true { isWaiting = false }
        }
        let deadline = ContinuousClock.now + .seconds(1.5)
        while isWaiting, openThread != thread, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if openThread != thread { webView.load(URLRequest(url: thread.url)) }
    }

    /// Lets the page react to a click on a notification whose chat is unknown.
    public func clickPageNotification(id: Int) {
        webView.callAsyncJavaScript(
            "window.betterMessage?.clickNotification(id)",
            arguments: ["id": id], in: nil, in: PageScripts.world, completionHandler: nil
        )
    }

    fileprivate func receive(_ message: PageMessage) {
        switch message {
        case .chatList(let rows): onChatList(rows)
        case .notification(let notification): onPageNotification(notification)
        }
    }
}

extension ChatPage: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onDocumentStart()
    }
}

extension ChatPage: WKUIDelegate {
    /// Nothing in the app uses the camera or microphone.
    public func webView(
        _ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        .deny
    }
}

/// The only way from the page into the app. Checks the sender, then the content.
private final class Bridge: NSObject, WKScriptMessageHandler {
    private weak var page: ChatPage?

    init(page: ChatPage) { self.page = page }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard URLPolicy.acceptsScriptMessage(
            isMainFrame: message.frameInfo.isMainFrame,
            scheme: origin.protocol, host: origin.host, port: origin.port
        ), let message = PageMessage(body: message.body) else { return }
        page?.receive(message)
    }
}
