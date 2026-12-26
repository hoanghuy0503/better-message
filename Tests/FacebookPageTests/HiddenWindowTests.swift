import AppKit
import BetterMessageCore
@testable import FacebookPage
import XCTest

/// The app's main promise: messages keep arriving after the window is closed.
@MainActor
final class HiddenWindowTests: XCTestCase {
    /// WebKit's default is to freeze a page a few seconds after its window goes away, so this has
    /// to stay hidden well past that. See `inactiveSchedulingPolicy` in ChatPage.
    func testMessagesArriveOnceEachLongAfterTheWindowCloses() async throws {
        let test = try await TestPage()
        var alerts: [String] = []
        let watcher = MessageWatcher(page: test.page, isWatching: { false }, onAlert: { alerts.append("\($0.sender): \($0.text)") })

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = test.page.webView
        window.orderBack(nil)
        try await test.run("show([{ id: 1001, name: 'Alice Example', text: 'hi' }, { id: 1002, name: 'Bob Sample', text: 'yo' }]); 0")
        try await Task.sleep(for: .seconds(2))
        window.orderOut(nil)

        // The page receives five messages by itself. Each one moves its chat to the top of the list
        // and is also announced by the page, so every message is reported twice.
        try await test.run("""
            const chats = [{ id: 1001, name: 'Alice Example', text: 'hi' }, { id: 1002, name: 'Bob Sample', text: 'yo' }];
            let count = 0;
            const timer = setInterval(() => {
              const chat = Object.assign(chats.pop(), { text: `message ${++count}`, time: 'now', unread: true });
              chats.unshift(chat);
              show(chats);
              new Notification(chat.name, { body: chat.text });
              if (count === 5) clearInterval(timer);
            }, 3000); 0
            """)
        try await test.waitUntil(timeout: .seconds(40)) { alerts.count >= 5 }
        // Long enough for the second report of the last message.
        try await Task.sleep(for: .seconds(2))

        let state = try await test.run("document.visibilityState")
        XCTAssertEqual(state as? String, "hidden")
        XCTAssertEqual(alerts, (1...5).map { "\($0 % 2 == 1 ? "Bob Sample" : "Alice Example"): message \($0)" })
        withExtendedLifetime((watcher, window)) {}
    }
}
