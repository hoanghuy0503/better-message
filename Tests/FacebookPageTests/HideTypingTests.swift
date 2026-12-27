@testable import FacebookPage
import XCTest

/// Typing in Facebook's own message box, and whether others would see it.
@MainActor
final class HideTypingTests: XCTestCase {
    /// Writes a message in both kinds of chats and sends it. Returns what others would have seen before it arrived.
    private func typingSeen(in test: TestPage, file: StaticString = #filePath, line: UInt = #line) async throws -> [String] {
        for path in ["/messages/t/1001/", "/messages/e2ee/t/1002/"] {
            try await test.run("openChat('\(path)'); document.execCommand('insertText', false, 'Hello'); 0")
            // The invented editor is ready to send after 20 milliseconds.
            try await Task.sleep(for: .milliseconds(100))
            try await test.run("document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' })); 0")
        }
        let sent = try await test.run("sent") as? [String]
        XCTAssertEqual(sent, ["1001: Hello", "1002: Hello"], file: file, line: line)
        return try await test.run("typing") as! [String]
    }

    func testNobodySeesTyping() async throws {
        let test = try await TestPage(hidesTyping: true)
        test.page.onTypingVisibilityChange = { XCTFail("the private field would appear") }
        let seen = try await typingSeen(in: test)
        XCTAssertEqual(seen, [])
        XCTAssertFalse(test.page.revealsTyping)
    }

    func testItMakesNoDifferenceWhenFacebooksLoaderIsReady() async throws {
        // The scripts are, in this order: the queue, the function, and the loader.
        var scripts = TestPage.messages.components(separatedBy: "<script>")
        scripts.swapAt(2, 3)
        let test = try await TestPage(html: scripts.joined(separator: "<script>"), hidesTyping: true)
        let seen = try await typingSeen(in: test)
        XCTAssertEqual(seen, [])
        XCTAssertFalse(test.page.revealsTyping)
    }

    func testOthersSeeTypingUnlessTheUserHidesIt() async throws {
        let test = try await TestPage()
        let seen = try await typingSeen(in: test)
        XCTAssertEqual(seen, ["1001: typing", "1001: idle", "1002: typing", "1002: idle"])
        XCTAssertFalse(test.page.revealsTyping, "there is nothing to warn about")
    }

    func testNoticesWhenFacebookHasChanged() async throws {
        let name = "mwIsTypingIndicatorDisabledForThread"
        for (known, new) in [(name, "somethingElse"), (".default", ".ask")] {
            let test = try await TestPage(html: TestPage.messages.replacingOccurrences(of: known, with: new), hidesTyping: true)
            XCTAssertFalse(test.page.revealsTyping)
            // Before the user types anything.
            try await test.run("openChat('/messages/t/1001/'); 0")
            try await test.waitUntil { test.page.revealsTyping }

            try await test.load(address: "https://www.facebook.com/messages/")
            XCTAssertFalse(test.page.revealsTyping, "Facebook has changed it back")
        }
    }

    /// Loading the page again would clear the form.
    func testALoginIsNotDisturbed() async throws {
        let test = try await TestPage(address: "https://www.facebook.com/login/")
        test.page.hidesTyping = true
        XCTAssertFalse(test.page.webView.isLoading)

        // The messages come as a new page. If they ever do not, the app must not pretend that typing is hidden.
        try await test.run("openChat('/messages/t/1001/'); 0")
        try await test.waitUntil { test.page.revealsTyping }
    }

    /// Facebook's page can only be told while it loads.
    func testAChangeLoadsThePageAgain() async throws {
        let test = try await TestPage()
        var problems: [PageProblem?] = []
        test.page.onProblem = { problems.append($0) }
        try await test.run("openChat('/messages/t/1001/'); 0")
        try await test.waitUntil { test.page.openThread != nil }

        test.page.hidesTyping = false
        XCTAssertFalse(test.page.webView.isLoading)
        test.page.hidesTyping = true
        try await test.waitUntil { test.loads == ["https://www.facebook.com/messages/t/1001/"] }

        // Others could still see typing in the old page.
        test.page.webView(test.page.webView, didFailProvisionalNavigation: nil, withError: URLError(.notConnectedToInternet))
        guard case .unreachable = problems.last else { return XCTFail("the old page is still showing") }
        test.page.connection?.stop()
    }
}
