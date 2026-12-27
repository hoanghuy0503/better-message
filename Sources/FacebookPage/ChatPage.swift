import AppKit
import BetterMessageCore
import WebKit

public enum PageProblem {
    /// Nothing is shown, for example because there is no internet connection. The page keeps trying.
    case unreachable(any Error)
    /// Nothing is shown, because the page crashed several times in a row.
    case crashing
    /// Loading failed, but the page from before is still there and works.
    case notReloaded(any Error)
}

/// The web view showing Facebook's messages page, with the scripts and bridge attached.
@MainActor
public final class ChatPage: NSObject {
    public let webView: WKWebView

    public var onDocumentStart: () -> Void = {}
    /// The rows the page holds, and whether they start with the most recent chat.
    public var onChatList: ([ChatRow], _ isAtTop: Bool) -> Void = { _, _ in }
    public var onPageNotification: (PageNotification) -> Void = { _ in }
    /// An address that belongs in the user's browser.
    public var onExternalLink: (URL) -> Void = { _ in }
    /// The page asks for files to send. The app lets the user choose them.
    public var onChooseFiles: (_ allowsSeveral: Bool, _ allowsFolders: Bool) async -> [URL]? = { _, _ in nil }
    /// The user tried to call, and Facebook does not allow it in this app.
    public var onRefusedCall: () -> Void = {}
    public var onAddressChange: () -> Void = {}
    /// The page shows something other than messages, such as the login form. Someone else may log in next.
    public var onLeavingMessages: () -> Void = {}
    /// `isOpenChatUnread` may have changed.
    public var onReadingChange: () -> Void = {}
    public var onTextFocus: (TextFocus) -> Void = { _ in }
    /// `revealsTyping` has changed.
    public var onTypingVisibilityChange: () -> Void = {}
    /// The user pressed a key while the page has the focus. Returning true keeps it from the page.
    public var onKeyDown: (NSEvent) -> Bool = { _ in false }
    /// Called with nil when the page is back.
    public var onProblem: (PageProblem?) -> Void = { _ in }
    public var onDownload: (DownloadEvent) -> Void {
        get { downloads.onEvent }
        set { downloads.onEvent = newValue }
    }

    /// Whether message pages are shown without Facebook's top bar.
    public var hidesTopBar = true {
        didSet {
            scripts.setTopBarHidden(hidesTopBar)
            call("window.betterMessage?.setTopBarHidden(isHidden)", ["isHidden": hidesTopBar])
        }
    }

    /// Keeps Facebook's page from telling others that the user is typing. A change loads the messages again, because
    /// the page can only be told while it loads.
    public var hidesTyping = false {
        didSet {
            guard hidesTyping != oldValue else { return }
            scripts.hidesTyping = hidesTyping
            // A login must not be disturbed. The messages that follow it are a new page.
            guard hasDocument, isOnMessages else { return }
            // The old page must not stay if there is no connection.
            hasDocument = false
            reload()
        }
    }

    /// Others can see when the user types in Facebook's message box, although `hidesTyping` is on. This happens if
    /// Facebook changes its page.
    public private(set) var revealsTyping = false {
        didSet { if revealsTyping != oldValue { onTypingVisibilityChange() } }
    }

    private var scripts: PageScripts!
    private let downloads: Downloads
    let messageBox: MessageBox
    private var addressObservation: NSKeyValueObservation?
    private var busyWatcher: BusyWatcher?
    /// The chat below an open photo, or in the list next to a message folder.
    private var lastThread: ChatThread?
    /// The chats in the main list, and whether they are unread.
    private var listedThreads: [ChatThread: Bool] = [:]
    private var feedRedirects = RetryLimiter()
    private var crashReloads = RetryLimiter()
    private var hasDocument = false
    /// Exists while Facebook cannot be reached.
    private(set) var connection: ConnectionWatcher?
    /// See `createWebViewWith`.
    private var emptyWindow: WKWebView?
    /// A variable for the sake of the tests, which never use the network.
    lazy var startDownload: (URL) -> Void = { [webView, downloads] url in
        webView.startDownload(using: URLRequest(url: url)) { downloads.add($0) }
    }

    /// Pastes into whatever has the focus on the page. A variable, because the tests leave the user's clipboard alone.
    lazy var paste: () -> Void = { [webView] in webView.perform(#selector(NSText.paste)) }

    /// The parameters are for tests. The default data store keeps the user logged in.
    public init(
        dataStore: WKWebsiteDataStore = .default(), downloadsFolder: URL = .downloadsDirectory,
        unfinishedFolder: URL = .temporaryDirectory.appending(path: "Unfinished Downloads")
    ) {
        downloads = Downloads(folder: downloadsFolder, unfinished: unfinishedFolder)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        // Required for messages to arrive while the window is closed. With the default policy,
        // WebKit freezes the page a few seconds after its window goes away.
        configuration.preferences.inactiveSchedulingPolicy = .none
        // Still, macOS puts the page to sleep about half a minute after its window is closed or covered (App Nap).
        // Then `raisePriority` cannot help it, and messages come seconds late on a busy computer. WebKit has a switch
        // for this, but not a public one, so a future version may not have it.
        if configuration.preferences.responds(to: NSSelectorFromString("_setAppNapEnabled:")) {
            configuration.preferences.setValue(false, forKey: "appNapEnabled")
        }
        // Pages may open windows, and so the browser, only in response to a click.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false

        let view = PageView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: configuration)
        webView = view
        messageBox = MessageBox(webView: view)
        super.init()
        view.onSaveImage = { [weak self] in self?.call("window.betterMessage?.saveImage()") }
        view.onKeyDown = { [weak self] event in
            guard let self, !isOwnKeyPress(event) else { return false }
            return onKeyDown(event)
        }

        scripts = PageScripts(controller: configuration.userContentController, handler: Bridge(page: self))
        webView.navigationDelegate = self
        webView.uiDelegate = self
        // Facebook moves between pages without loading a new document, which only this notices.
        addressObservation = webView.observe(\.url) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.addressDidChange() }
        }
        busyWatcher = BusyWatcher { [weak self] in self?.raisePriority() }
    }

    /// The chat in the address bar, if any.
    public var openThread: ChatThread? { webView.url.flatMap(ChatThread.init(url:)) }

    public var isOnMessages: Bool { webView.url.map(URLPolicy.isMessagesPage) ?? false }

    /// Whether the open chat has unread messages. Facebook marks them as read once the page has the keyboard focus.
    /// Nil if the main list does not tell, for example because the chat is in a folder.
    public var isOpenChatUnread: Bool? {
        openThread.flatMap { $0.folder == nil ? listedThreads[$0] : nil }
    }

    public func loadMessages() {
        webView.load(URLRequest(url: URLPolicy.messagesURL))
    }

    /// Loads the page again. The open chat stays open.
    public func reload() {
        if hasDocument { webView.reload(); return }
        // After a crash or a failed load there is nothing WebKit could reload.
        if let url = webView.url { webView.load(URLRequest(url: url)) } else { loadLastChat() }
    }

    private func loadingFailed(_ error: any Error, isDocumentLost: Bool = false) {
        let error = error as NSError
        // Not a problem: another address took over, or the answer became a download.
        let isInterrupted = (error.domain, error.code) == (NSURLErrorDomain, NSURLErrorCancelled)
            || (error.domain, error.code) == ("WebKitErrorDomain", 102)
        guard !isInterrupted else { return }

        if isDocumentLost { hasDocument = false }
        guard !hasDocument else { return onProblem(.notReloaded(error)) }
        onProblem(.unreachable(error))
        connection = connection ?? ConnectionWatcher { [weak self] in
            guard let self, !webView.isLoading else { return }
            reload()
        }
    }

    private func loadLastChat() {
        webView.load(URLRequest(url: lastThread?.url ?? URLPolicy.messagesURL))
    }

    private func addressDidChange() {
        // Another account may log in, and does not have the same chats.
        if let openThread {
            lastThread = openThread
        } else if webView.url != nil, !isOnMessages {
            lastThread = nil
            onLeavingMessages()
        }
        call("window.betterMessage?.update()")
        onAddressChange()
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

    /// Sends a message through Facebook's own message box. Call only when the user has just submitted it.
    ///
    /// - Returns: nil once Facebook has taken the message. After any problem but `.unknown` it was not sent.
    public func send(_ message: OutgoingMessage) async -> SendProblem? {
        guard openThread?.path == message.thread.path else { return .chatChanged }
        return await messageBox.send(message)
    }

    /// Pastes the picture or file on the clipboard into Facebook's own message box, without sending it. Call only when
    /// the user has just pasted it.
    public func pasteFile(into thread: ChatThread) async -> SendProblem? {
        if let problem = await messageBox.prepareToPaste(into: thread) { return problem }
        paste()
        return nil
    }

    /// WebKit gives a key press back to the app if the page has no use for it. This tells whether it was pressed
    /// by `send`, and not by the user.
    public func isOwnKeyPress(_ event: NSEvent) -> Bool { event === messageBox.enter }

    /// The user is in the private composer now. If the focus moves into Facebook's box next, it was not their choice.
    public func userLeftMessageBox() { call("window.betterMessage?.forgetChosenBox()") }

    /// Scrolls the chat list back to its top, where new messages appear. Call when the user is done
    /// with the window. The list also does this by itself after a minute or two without use.
    public func showNewestChats() {
        call("window.betterMessage?.showNewestChats()")
    }

    fileprivate func receive(_ message: PageMessage) {
        switch message {
        case .chatList(let rows, let isAtTop):
            onChatList(rows, isAtTop)
            listedThreads = Dictionary(rows.map { ($0.thread, $0.isUnread) }, uniquingKeysWith: { first, _ in first })
            onReadingChange()
        case .notification(let notification): onPageNotification(notification)
        case .refusedCall: onRefusedCall()
        case .textFocus(let focus): onTextFocus(focus)
        case .typing(let isVisible): revealsTyping = hidesTyping && isVisible
        case .feed: if feedRedirects.allowsAttempt(now: .now) { loadMessages() }
        case .link(let url): follow(url)
        case .file(let url): URLPolicy.isFacebookFile(url) ? startDownload(url) : follow(url)
        }
    }

    /// Opens an address the user chose: messages here, anything else in the browser.
    private func follow(_ url: URL) {
        switch URLPolicy.destination(of: url, isLink: true) {
        case .app(let url): webView.load(URLRequest(url: url))
        case .browser(let url): onExternalLink(url)
        case .nowhere: break
        }
    }

    /// While the window is closed or covered, macOS runs the page at its lowest priority. That saves energy, but as
    /// long as other programs use all processors, the page gets no time and messages do not arrive. WebKit raises the
    /// priority while a script from the app is running, so this one takes ten seconds to do nothing.
    private func raisePriority() {
        guard isOnMessages else { return }
        call("await new Promise((resolve) => setTimeout(resolve, 10_000))")
    }

    private func call(_ script: String, _ arguments: [String: Any] = [:]) {
        webView.callAsyncJavaScript(
            script, arguments: arguments, in: nil, in: PageScripts.world, completionHandler: nil
        )
    }
}

extension ChatPage: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        hasDocument = true
        revealsTyping = false
        connection?.stop()
        connection = nil
        onProblem(nil)
        onDocumentStart()
    }

    public func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
    ) {
        if webView === self.webView { loadingFailed(error) }
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        if webView === self.webView { loadingFailed(error, isDocumentLost: true) }
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === self.webView else { return }
        hasDocument = false
        crashReloads.allowsAttempt(now: .now) ? reload() : onProblem(.crashing)
    }

    public func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if webView !== self.webView {
            if url.scheme == "about" { return .allow }
            emptyWindow = nil
            follow(url)
            return .cancel
        }
        // Frames inside the page are Facebook's business. New windows come to `createWebViewWith`.
        guard action.targetFrame?.isMainFrame == true else { return .allow }
        // A file that the page made itself, such as one it decrypted.
        if action.shouldPerformDownload { return .download }

        let isLink = action.navigationType == .linkActivated && isOnMessages
        switch URLPolicy.destination(of: url, isLink: isLink) {
        case .app(url) where URLPolicy.isMediaViewer(url): loadLastChat()
        case .app(url): return .allow
        case .app(let target): webView.load(URLRequest(url: target))
        case .browser(let target): onExternalLink(target)
        case .nowhere: break
        }
        return .cancel
    }

    public func webView(
        _ webView: WKWebView, decidePolicyFor response: WKNavigationResponse
    ) async -> WKNavigationResponsePolicy {
        Self.policy(for: response.response, canShow: response.canShowMIMEType)
    }

    /// Saves what cannot be shown, and what the server wants to be saved.
    static func policy(for response: URLResponse, canShow: Bool) -> WKNavigationResponsePolicy {
        let disposition = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        let isAttachment = disposition?.lowercased().hasPrefix("attachment") ?? false
        if canShow && !isAttachment { return .allow }
        return response.url.map(URLPolicy.isFacebookFile) == true ? .download : .cancel
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        downloads.add(download)
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        downloads.add(download)
    }
}

extension ChatPage: WKUIDelegate {
    public func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo
    ) async -> [URL]? {
        await onChooseFiles(parameters.allowsMultipleSelection, parameters.allowsDirectories)
    }

    /// The app has one window, so a page never gets another one.
    public func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url, !["about", nil].contains(url.scheme) {
            follow(url)
            return nil
        }
        // Facebook opens some links as an empty window and sets its address right after. Such a
        // window is never shown: it only waits for the address. One with a size is meant for a
        // call, and Facebook refuses calls in this app.
        guard windowFeatures.width == nil else { return nil }
        emptyWindow = WKWebView(frame: .zero, configuration: configuration)
        emptyWindow?.navigationDelegate = self
        return emptyWindow
    }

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
        guard let page, message.webView === page.webView, URLPolicy.acceptsScriptMessage(
            isMainFrame: message.frameInfo.isMainFrame,
            scheme: origin.protocol, host: origin.host, port: origin.port
        ), let message = PageMessage(body: message.body) else { return }
        page.receive(message)
    }
}
