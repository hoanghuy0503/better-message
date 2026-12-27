import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

/// The top bar, the news feed and links.
@MainActor
final class MessagesOnlyTests: XCTestCase {
    private let messages = "https://www.facebook.com/messages/"
    private let loginPage = """
        <div role="banner" id="picture" style="height: 700px">Invented login page</div>
        <form><input name="email"><input name="pass" type="password"></form>
        """
    private let feedPage = "<div role=\"banner\"><div id=\"bar\">Top bar</div></div><div role=\"main\">Invented news feed</div>"

    /// `[top of the conversation, its height, height of the page, height of the window]`
    private func layout(_ test: TestPage) async throws -> [Int] {
        try await test.run("""
            (() => { const box = document.getElementById('conversation').getBoundingClientRect();
              return [box.top, box.height, document.documentElement.scrollHeight, innerHeight]; })()
            """) as! [Int]
    }

    private func isVisible(_ selector: String, in test: TestPage) async throws -> Bool {
        try await test.run("document.querySelector('\(selector)').checkVisibility({ visibilityProperty: true })") as! Bool
    }

    /// Changes the address the way Facebook does, without loading a new document.
    private func go(to path: String, in test: TestPage) async throws {
        try await test.run("history.pushState(null, '', '\(path)'); 0")
        try await Task.sleep(for: .milliseconds(300))
    }

    // MARK: Top bar

    func testMessagesFillTheWindowWithoutTheTopBar() async throws {
        let test = try await TestPage(address: messages + "t/1001/")
        let isBarVisible = try await isVisible("#bar", in: test)
        XCTAssertFalse(isBarVisible)
        let layout = try await layout(test)
        XCTAssertEqual(layout, [0, layout[3], layout[3], layout[3]], "top, height, page, window")
        let scrolling = try await test.run("getComputedStyle(document.documentElement).overflowY") as? String
        XCTAssertEqual(scrolling, "auto", "no empty scroll bar")
    }

    func testTopBarCanBeShownAndHidden() async throws {
        let test = try await TestPage(hidesTopBar: false)
        var layout = try await layout(test)
        XCTAssertEqual(layout[0], 56, "a new page follows the setting")
        test.page.hidesTopBar = true
        try await test.waitUntil { await (try? self.layout(test))?[0] == 0 }
        test.page.hidesTopBar = false
        try await test.waitUntil { await (try? self.layout(test))?[0] == 56 }
        layout = try await self.layout(test)
        XCTAssertEqual(layout[1], layout[3] - 56)
    }

    func testOnlyTheTopBarIsHidden() async throws {
        let test = try await TestPage()
        try await test.run("""
            document.getElementById('conversation').innerHTML = `
              <div role="banner" id="inside">Header of a chat</div>
              <div class="__fb-light-mode"><div id="nested" style="height: var(--header-height)"></div></div>`; 0
            """)
        let isInsideVisible = try await isVisible("#inside", in: test)
        XCTAssertTrue(isInsideVisible)
        let nested = try await test.run("document.getElementById('nested').offsetHeight") as? Int
        XCTAssertEqual(nested, 0, "a light or dark section sets the height again")
    }

    func testAPhotoCanBeClosedWithTheButtonInTheTopBar() async throws {
        let test = try await TestPage(address: messages + "t/1001/")
        var isButtonVisible = try await isVisible("#close", in: test)
        XCTAssertFalse(isButtonVisible, "no photo is open")

        try await test.run("showPhoto(true); 0")
        try await Task.sleep(for: .milliseconds(300))
        let box = try await test.run("""
            (() => { const box = document.getElementById('close').getBoundingClientRect();
              return [box.left, box.top, box.width, box.height]; })()
            """) as? [Int]
        XCTAssertEqual(box, [16, 8, 40, 40], "in its usual place, not cut off by the window")
        for selector in ["#home", "#bar", "#account"] {
            let isRestVisible = try await isVisible(selector, in: test)
            XCTAssertFalse(isRestVisible, selector)
        }
        let top = try await test.run("document.elementFromPoint(600, 28).id") as? String
        XCTAssertEqual(top, "photo", "the photo's own buttons are not covered")

        try await test.click("#close")
        try await test.waitUntil { await (try? self.isVisible("#photo", in: test)) == false }
        isButtonVisible = try await isVisible("#close", in: test)
        XCTAssertFalse(isButtonVisible, "the photo is closed")
        let layout = try await layout(test)
        XCTAssertEqual(layout[0], 0, "top of the chat")
    }

    func testReloadingKeepsTheChatButNotThePhoto() async throws {
        let test = try await TestPage(address: messages + "e2ee/t/1001/")
        test.page.reload()
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages + "e2ee/t/1001/"])

        // Loaded directly, a photo has no button to close it.
        test.loads = []
        try await go(to: "/messenger_media/?thread_id=1001", in: test)
        test.page.reload()
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages + "e2ee/t/1001/"])

        // After a login the chat may not exist in the other account.
        test.loads = []
        try await go(to: "/login/", in: test)
        try await go(to: "/messenger_media/?thread_id=1001", in: test)
        test.page.reload()
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages])
        XCTAssertEqual(test.browser, [])
    }

    func testPagesTallerThanTheWindowStillScroll() async throws {
        let test = try await TestPage()
        try await test.run("document.body.insertAdjacentHTML('beforeend', '<div style=\"height: 3000px\"></div>'); scrollTo(0, 500); 0")
        let position = try await test.run("scrollY") as? Int
        XCTAssertEqual(position, 500)
    }

    func testOtherPagesKeepTheirLayout() async throws {
        for path in ["/login.php?next=x", "/checkpoint/1/", "/two_step_verification/two_factor/", "/alice.example", "/messagesfan"] {
            let test = try await TestPage(address: "https://www.facebook.com" + path, html: loginPage)
            let isPictureVisible = try await isVisible("#picture", in: test)
            XCTAssertTrue(isPictureVisible, path)
            XCTAssertEqual(test.loads + test.browser, [], path)
        }
    }

    // MARK: News feed

    func testTheFeedIsReplacedByMessagesAndNeverShown() async throws {
        for path in ["/", "/?ref=x#y", "/home.php", "/home.php?sk=h_chr"] {
            let test = try await TestPage(address: "https://www.facebook.com" + path, html: feedPage)
            try await test.waitUntil { !test.loads.isEmpty }
            XCTAssertEqual(test.loads, [messages], path)
            let isFeedVisible = try await isVisible("[role=main]", in: test)
            XCTAssertFalse(isFeedVisible, path)
        }
    }

    func testTheFeedIsLeftBeforeItHasFinishedLoading() async throws {
        // Everything after the script arrives later, so a password field there cannot be seen in time.
        let page = "<div role='banner'><div role='navigation'></div></div><script>0</script>" + loginPage
        let test = try await TestPage(address: "https://www.facebook.com/", html: page)
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages])
    }

    func testTheLoginFormAtTheFeedsAddressIsLeftAlone() async throws {
        for path in ["/", "/home.php", "/?stype=lo&x=1"] {
            let test = try await TestPage(address: "https://www.facebook.com" + path, html: loginPage)
            // Facebook may turn the field into plain text to show the password, and change the address.
            try await test.run("document.querySelector('[name=pass]').type = 'text'; 0")
            try await go(to: "/?next=x", in: test)
            XCTAssertEqual(test.loads + test.browser, [], path)
            let isFormVisible = try await isVisible("form", in: test)
            XCTAssertTrue(isFormVisible, path)
            let isPictureVisible = try await isVisible("#picture", in: test)
            XCTAssertTrue(isPictureVisible, path)
        }
    }

    func testMovingToTheFeedWithoutAReloadIsNoticed() async throws {
        let test = try await TestPage(address: messages + "t/1001/")
        try await go(to: "/", in: test)
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages])
        let isListVisible = try await isVisible("#side", in: test)
        XCTAssertFalse(isListVisible)

        try await go(to: "/messages/t/1002/", in: test)
        let isListVisibleAgain = try await isVisible("#side", in: test)
        XCTAssertTrue(isListVisibleAgain)
    }

    func testMovingToAnAccountPageWithoutAReloadIsLeftAlone() async throws {
        for path in ["/login/", "/checkpoint/1/", "/some_new_step/"] {
            let test = try await TestPage()
            try await go(to: path, in: test)
            XCTAssertEqual(test.loads + test.browser, [], path)
            let isBarVisible = try await isVisible("#bar", in: test)
            XCTAssertTrue(isBarVisible, path)
        }
    }

    func testFacebookWinsIfItInsistsOnTheFeed() async throws {
        let test = try await TestPage()
        for loads in [1, 2, 3, 3, 3, 3] {
            try await go(to: "/", in: test)
            try await test.waitUntil { test.loads.count >= loads }
            try await go(to: "/messages/", in: test)
        }
        XCTAssertEqual(test.loads, [messages, messages, messages])

        // Nothing replaces the page now, so it has to become visible again.
        try await go(to: "/", in: test)
        for isListVisible in [false, true] {
            try await test.waitUntil { await (try? self.isVisible("#side", in: test)) == isListVisible }
        }
    }

    // MARK: Links

    /// Puts a link into the conversation, clicks it with the mouse and returns the clicks the page saw.
    private func click(_ attributes: String, in test: TestPage, _ modifiers: NSEvent.ModifierFlags = []) async throws -> Int {
        try await test.run("""
            window.clicks = 0;
            window.isMouseUp = false;
            addEventListener('mouseup', () => { isMouseUp = true }, { capture: true, once: true });
            document.getElementById('conversation').innerHTML = `<a id="link" \(attributes)><span id="inner">A link in a chat</span></a>`; 0
            """)
        try await test.click("#inner", modifiers)
        try await test.waitUntil { await (try? test.run("isMouseUp")) as? Bool == true }
        try await Task.sleep(for: .milliseconds(300))
        return try await test.run("window.clicks") as! Int
    }

    func testLinksOpenInTheBrowserWithoutThePageKnowing() async throws {
        let test = try await TestPage(address: messages + "t/1001/")
        for (attributes, target) in [
            ("href='https://example.com/a?b=1'", "https://example.com/a?b=1"),
            ("target='_blank' href='https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2Fc%3Fd%3D1%26e%3D2&h=AT0'", "https://example.com/c?d=1&e=2"),
            ("href='/alice.example'", "https://www.facebook.com/alice.example"),
            ("href='https://www.facebook.com/reel/1'", "https://www.facebook.com/reel/1"),
            ("href='/'", "https://www.facebook.com/"),
        ] {
            test.browser = []
            let clicks = try await click(attributes, in: test)
            try await test.waitUntil { !test.browser.isEmpty }
            XCTAssertEqual(test.browser, [target], attributes)
            XCTAssertEqual(clicks, 0, attributes)
        }
        XCTAssertEqual(test.loads, [])
        XCTAssertEqual(test.page.openThread?.id, "1001", "the chat stays open")
    }

    func testLinksToMessagesAndAccountPagesBelongToThePage() async throws {
        for href in [
            "/messages/t/1002/", "/messages/requests/", "/messenger_media/?thread_id=1", "/login/?next=x", "/checkpoint/1/", "#", "blob:x",
        ] {
            let test = try await TestPage(address: messages + "t/1001/")
            let clicks = try await click("href='\(href)' onclick='event.preventDefault()'", in: test)
            XCTAssertEqual(clicks, 1, href)
            XCTAssertEqual(test.browser, [], href)
        }
    }

    func testLinksOnOtherPagesAreLeftAlone() async throws {
        let page = "<a id=\"link\" href=\"/recover/initiate/\">Forgotten password?</a>" + loginPage
        let test = try await TestPage(address: "https://www.facebook.com/login.php", html: page)
        try await test.click("#link")
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, ["https://www.facebook.com/recover/initiate/"])
        XCTAssertEqual(test.browser, [])
    }

    func testNewWindowsBecomeBrowserTabs() async throws {
        for script in [
            "window.open('https://example.com/a', '_blank')",
            "window.open('https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2Fa', '_blank', 'width=500,height=400')",
            "{ const tab = window.open('', '_blank'); tab.location = 'https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com%2Fa'; }",
        ] {
            let test = try await TestPage()
            _ = try await click("role=button onclick=\"\(script)\"", in: test)
            try await test.waitUntil { !test.browser.isEmpty }
            XCTAssertEqual(test.browser, ["https://example.com/a"], script)
            XCTAssertEqual(test.loads, [], script)
        }
        let test = try await TestPage()
        _ = try await click("href='https://example.com/a'", in: test, .command)
        try await test.waitUntil { !test.browser.isEmpty }
        XCTAssertEqual(test.browser, ["https://example.com/a"], "with the Command key")
    }

    func testNewWindowsForMessagesOpenInTheApp() async throws {
        let test = try await TestPage()
        _ = try await click("role=button onclick=\"window.open('/messages/t/1002/')\"", in: test)
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [messages + "t/1002/"])
        XCTAssertEqual(test.browser, [])
    }

    func testCallWindowsAreRefused() async throws {
        let test = try await TestPage()
        _ = try await click("role=button onclick=\"window.result = String(window.open('', '', 'width=960,height=540'))\"", in: test)
        let result = try await test.run("window.result") as? String
        XCTAssertEqual(result, "null")
    }

    func testOnlyAClickCanOpenTheBrowser() async throws {
        // The page has to try this by itself: WebKit treats scripts run by a test as a click.
        let test = try await TestPage(html: """
            <script>addEventListener('load', () => { window.result = String(window.open('https://example.com/', '_blank')) })</script>
            """)
        try await Task.sleep(for: .milliseconds(300))
        let result = try await test.run("window.result") as? String
        XCTAssertEqual(result, "null")
        XCTAssertEqual(test.browser, [])
    }

    func testDangerousAddressesOpenNothing() async throws {
        let test = try await TestPage()
        for href in ["file:///etc/passwd", "x-apple.systempreferences:x", "data:text/html,x"] {
            _ = try await click("href='\(href)'", in: test)
            XCTAssertEqual(test.browser + test.loads, [], href)
        }
    }
}
