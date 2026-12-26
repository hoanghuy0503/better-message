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
        var alerts: [String] = [], badge: [Int] = []
        let watcher = MessageWatcher(
            page: test.page, isWatching: { false },
            onAlert: { alerts.append("\($0.sender): \($0.text)") }, onUnreadCount: { badge.append($0) }
        )
        test.window.orderBack(nil)
        try await test.run("show([{ id: 1001, name: 'Alice Example', text: 'hi' }, { id: 1002, name: 'Bob Sample', text: 'yo' }]); 0")
        try await Task.sleep(for: .seconds(2))
        test.window.orderOut(nil)

        // The page receives five messages by itself. Each one moves its chat to the top of the list.
        // The page also announces the first three, so those are reported twice.
        try await test.run("""
            const chats = [{ id: 1001, name: 'Alice Example', text: 'hi' }, { id: 1002, name: 'Bob Sample', text: 'yo' }];
            const texts = ['message 1', 'message 2', 'message 3', emoji('👍'), emoji('🎉')];
            let count = 0;
            const timer = setInterval(() => {
              const chat = Object.assign(chats.pop(), { text: texts[count++], time: 'now', unread: true });
              chats.unshift(chat);
              show(chats);
              if (count <= 3) new Notification(chat.name, { body: chat.text });
              if (count === texts.length) clearInterval(timer);
            }, 3000); 0
            """)
        try await test.waitUntil(timeout: .seconds(40)) { alerts.count >= 5 }
        // Long enough for the second report of the last message.
        try await Task.sleep(for: .seconds(2))

        let state = try await test.run("document.visibilityState")
        XCTAssertEqual(state as? String, "hidden")
        XCTAssertEqual(alerts, [
            "Bob Sample: message 1", "Alice Example: message 2", "Bob Sample: message 3", "Alice Example: 👍", "Bob Sample: 🎉",
        ])
        XCTAssertEqual(badge, [1, 2], "one unread chat, then both")
        withExtendedLifetime(watcher) {}
    }
}
