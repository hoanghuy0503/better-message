import AppKit
import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

/// The app's real web view showing the invented page. Nothing is loaded from the network.
@MainActor
final class TestPage {
    let page = ChatPage(dataStore: .nonPersistent())
    var rows: [ChatRow] = []
    var reports = 0
    var notifications: [PageNotification] = []

    init(address: String = "https://www.facebook.com/messages/") async throws {
        _ = NSApplication.shared
        page.onChatList = { [weak self] in self?.rows = $0; self?.reports += 1 }
        page.onPageNotification = { [weak self] in self?.notifications.append($0) }

        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/chat-list.html")
        page.webView.loadHTMLString(try String(contentsOf: file, encoding: .utf8), baseURL: URL(string: address)!)
        try await waitUntil { await (try? self.run("typeof show")) as? String == "function" }
    }

    /// Runs a script the way the page itself would, unless another world is given.
    @discardableResult
    func run(_ script: String, in world: WKContentWorld = .page) async throws -> Any? {
        try await page.webView.evaluateJavaScript(script, in: nil, contentWorld: world)
    }

    /// Shows these chats and waits until the app has been told about them.
    func show(_ chats: String) async throws {
        rows = []
        try await run("show([\(chats)]); 0")
        try await waitUntil { !self.rows.isEmpty }
    }

    func waitUntil(
        timeout: Duration = .seconds(5), file: StaticString = #filePath, line: UInt = #line,
        _ condition: @MainActor () async -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while await !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("Timed out", file: file, line: line) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
