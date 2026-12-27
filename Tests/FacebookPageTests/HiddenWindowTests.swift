import AppKit
@testable import BetterMessage
@testable import BetterMessageCore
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
        // The page also announces the first three, so those are reported twice. In the end, the last one is sent again.
        try await test.run("""
            const chats = [{ id: 1001, name: 'Alice Example', text: 'hi' }, { id: 1002, name: 'Bob Sample', text: 'yo' }];
            const texts = ['message 1', 'message 2', 'message 3', emoji('👍'), emoji('🎉')];
            let count = 0;
            const timer = setInterval(() => {
              if (count === texts.length) {
                clearInterval(timer);
                sendAgain(chats[0].id, Date.now());
                return;
              }
              const chat = Object.assign(chats.pop(), { text: texts[count++], time: 'now', unread: true, sentAt: Date.now() });
              chats.unshift(chat);
              show(chats);
              if (count <= 3) new Notification(chat.name, { body: chat.text });
            }, 3000); 0
            """)
        try await test.waitUntil(timeout: .seconds(50)) { alerts.count >= 6 }
        // Long enough for another report of the last message.
        try await Task.sleep(for: .seconds(NotificationEngine.repeatTime + 2))

        let state = try await test.run("document.visibilityState")
        XCTAssertEqual(state as? String, "hidden")
        XCTAssertEqual(alerts, [
            "Bob Sample: message 1", "Alice Example: message 2", "Bob Sample: message 3", "Alice Example: 👍", "Bob Sample: 🎉",
            "Bob Sample: 🎉",
        ])
        XCTAssertEqual(badge, [1, 2], "one unread chat, then both")
        withExtendedLifetime(watcher) {}
    }

    /// Before the app announces a repeated message, it looks at the same list again. By then, the page may have another.
    func testTheSecondLookIsNeverAtAnOldList() async throws {
        let test = try await TestPage()
        var alerts: [String] = [], reports = 0
        let watcher = MessageWatcher(
            page: test.page, isWatching: { false },
            onAlert: { alerts.append("\($0.sender): \($0.text)") }, onUnreadCount: { _ in }
        )
        let receive = test.page.onChatList
        test.page.onChatList = { reports += 1; receive($0, $1) }
        func show(sentAt: Date, unread: Bool = true) async throws {
            reports = 0
            let state = "unread: \(unread), sentAt: \(Int(sentAt.timeIntervalSince1970 * 1000))"
            try await test.run("show([{ id: 1001, name: 'Alice Example', text: 'ok', time: 'now', \(state) }]); 0")
            try await test.waitUntil { reports > 0 }
        }
        let wait = Duration.seconds(NotificationEngine.repeatTime + 0.5)
        try await show(sentAt: .now)
        try await Task.sleep(for: .seconds(NotificationEngine.settlingTime + 1))

        let second = Date.now
        try await show(sentAt: second)
        try await show(sentAt: second, unread: false)
        try await Task.sleep(for: wait)
        XCTAssertEqual(alerts, [], "the chat has been read")

        let third = Date.now
        try await show(sentAt: third)
        try await test.load(address: "https://www.facebook.com/login/", html: "<p>Log in</p>")
        try await Task.sleep(for: wait)
        XCTAssertEqual(alerts, [], "the page has no chat list")
        try await test.load(address: "https://www.facebook.com/messages/")
        try await show(sentAt: third)
        try await test.waitUntil { !alerts.isEmpty }
        XCTAssertEqual(alerts, ["Alice Example: ok"])
        withExtendedLifetime(watcher) {}
    }

    /// macOS lets the window keep the keyboard while the app is hidden, so the page would think that the user is reading.
    func testTheWindowClosesWhileTheAppIsHidden() async throws {
        let test = try await TestPage()
        let window = TestWindow(page: test.page.webView, composer: PrivateComposer(page: test.page))
        window.orderBack(nil)
        window.appWillHide()
        XCTAssertFalse(window.isVisible)
        window.appDidUnhide()
        XCTAssertTrue(window.isVisible)

        // The user has closed it before.
        window.orderOut(nil)
        window.appWillHide()
        window.appDidUnhide()
        XCTAssertFalse(window.isVisible)
    }

    /// A window can also have the keyboard while nobody sees it, for example when the display is off.
    func testTheOpenChatStaysInThePageOnlyWhileTheUserSeesIt() async throws {
        let test = try await TestPage(address: "https://www.facebook.com/messages/t/1001/")
        let window = TestWindow(page: test.page.webView, composer: PrivateComposer(page: test.page))
        window.isInFront = true
        window.orderBack(nil)
        window.giveFocusToPage()
        let state = "(document.hasFocus() ? 'focus, ' : '') + document.visibilityState"
        try await test.waitUntil { await (try? test.run(state)) as? String == "focus, visible" }
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'one' }")
        XCTAssertEqual(test.rows.map(\.preview), [""])

        window.isVisibleToUser = false
        try await test.waitUntil { await (try? test.run(state)) as? String == "focus, hidden" }
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'two' }")
        XCTAssertEqual(test.rows.map(\.preview), ["two"])
    }

    /// While other programs use all processors, a page without a visible window would get no time at all.
    func testABusyComputerDoesNotStopThePage() async throws {
        let test = try await TestPage()
        let process = try XCTUnwrap(test.page.webView.value(forKey: "_webProcessIdentifier") as? pid_t)
        func priority() -> Int32 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            return proc_pidinfo(process, PROC_PIDTASKINFO, 0, &info, size) == size ? info.pti_priority : 0
        }
        test.window.orderBack(nil)
        test.window.orderOut(nil)
        for _ in 1...50 where priority() >= 10 { try await Task.sleep(for: .milliseconds(100)) }
        try XCTSkipUnless(priority() < 10, "This system does not slow down pages without a visible window")

        // Nothing in the background gets its turn, as if other programs were busy.
        let isOver = DispatchSemaphore(value: 0)
        for _ in 1...500 { DispatchQueue.global(qos: .background).async { isOver.wait() } }
        defer { for _ in 1...500 { isOver.signal() } }
        try await test.waitUntil { priority() >= 31 }
    }

    /// A page that macOS has put to sleep stays at the lowest priority. That takes half a minute and only happens to
    /// apps opened by macOS, so this looks at WebKit's switch.
    func testMacOSMayNotPutThePageToSleep() async throws {
        let preferences = try await TestPage().page.webView.configuration.preferences
        guard preferences.responds(to: NSSelectorFromString("_appNapEnabled")) else {
            return XCTFail("WebKit has no such switch any more, so pages sleep again")
        }
        XCTAssertEqual(preferences.value(forKey: "appNapEnabled") as? Bool, false)
    }
}
