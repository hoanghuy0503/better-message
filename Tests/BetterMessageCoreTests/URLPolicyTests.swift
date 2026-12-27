@testable import BetterMessageCore
import XCTest

final class URLPolicyTests: XCTestCase {
    func testKnowsWhereFacebookKeepsFiles() {
        for file in ["https://cdn.fbsbx.com/v/x.pdf", "https://scontent.fxyz1-1.fna.fbcdn.net/x.jpg", "https://www.facebook.com/x"] {
            XCTAssertTrue(URLPolicy.isFacebookFile(URL(string: file)!), file)
        }
        for other in [
            "http://cdn.fbsbx.com/x", "https://fbcdn.net.evil.com/x", "https://notfbcdn.net/x", "https://example.com/x",
            "blob:https://www.facebook.com/1", "file:///etc/passwd", "data:text/plain,x",
        ] {
            XCTAssertFalse(URLPolicy.isFacebookFile(URL(string: other)!), other)
        }
    }

    func testAcceptsFacebookAndItsSubdomains() {
        for host in ["facebook.com", "www.facebook.com", "m.facebook.com", "WWW.Facebook.COM", "a.b.facebook.com"] {
            XCTAssertTrue(URLPolicy.isFacebookHost(host), host)
        }
    }

    func testRejectsLookalikeHosts() {
        for host in [
            "facebook.com.evil.com", "www.facebook.com.evil.com", "evilfacebook.com", "facebook.com.",
            "facebook.co", "facebook.com:443", "facebook.com/evil.com", "facebook.com@evil.com",
            ".facebook.com.evil", "faceb00k.com", "fаcebook.com" /* Cyrillic а */, "messenger.com", "",
        ] {
            XCTAssertFalse(URLPolicy.isFacebookHost(host), host)
        }
    }

    func testAcceptsScriptMessagesOnlyFromTheMainFrameOverHTTPS() {
        func accepts(_ main: Bool, _ scheme: String, _ host: String, _ port: Int) -> Bool {
            URLPolicy.acceptsScriptMessage(isMainFrame: main, scheme: scheme, host: host, port: port)
        }
        XCTAssertTrue(accepts(true, "https", "www.facebook.com", 0))
        XCTAssertTrue(accepts(true, "https", "www.facebook.com", 443))
        XCTAssertFalse(accepts(false, "https", "www.facebook.com", 0), "embedded frame")
        XCTAssertFalse(accepts(true, "http", "www.facebook.com", 0), "not encrypted")
        XCTAssertFalse(accepts(true, "https", "www.facebook.com", 8443), "unusual port")
        XCTAssertFalse(accepts(true, "https", "facebook.com.evil.com", 0), "lookalike host")
        XCTAssertFalse(accepts(true, "about", "", 0))
    }

    // MARK: Where an address opens

    private func destination(_ address: String, isLink: Bool = true) -> URLPolicy.Destination {
        URLPolicy.destination(of: URL(string: address)!, isLink: isLink)
    }

    func testMessagesStayInTheApp() {
        for address in [
            "https://www.facebook.com/messages/", "https://www.facebook.com/messages", "https://facebook.com/messages/t/1001",
            "https://www.facebook.com/messages/e2ee/t/1001/", "https://www.facebook.com/messages/requests/?x=1#y",
            "https://www.facebook.com/messenger_media/?attachment_id=1&thread_id=2",
        ] {
            XCTAssertEqual(destination(address), .app(URL(string: address)!), address)
            XCTAssertTrue(URLPolicy.isMessagesPage(URL(string: address)!), address)
        }
    }

    func testOtherFacebookLinksOpenInTheBrowser() {
        for address in [
            "https://www.facebook.com/", "https://www.facebook.com/alice.example", "https://www.facebook.com/profile.php?id=1001",
            "https://www.facebook.com/groups/1/", "https://www.facebook.com/reel/1", "https://www.facebook.com/messagesfan",
            "https://www.facebook.com/loginfan", "https://www.facebook.com/help/", "https://www.facebook.com/privacy/policy/",
            "https://www.facebook.com/groupcall/LINK:example/", "http://www.facebook.com/messages/t/1001/",
        ] {
            XCTAssertEqual(destination(address), .browser(URL(string: address)!), address)
            XCTAssertFalse(URLPolicy.isMessagesPage(URL(string: address)!), address)
        }
    }

    func testAccountPagesAreNeverSentAway() {
        for address in [
            "https://www.facebook.com/login.php?next=x", "https://www.facebook.com/login/device-based/regular/login/",
            "https://www.facebook.com/checkpoint/1501/x/", "https://www.facebook.com/two_step_verification/two_factor/?flow=x",
            "https://www.facebook.com/two_factor/remember_browser/", "https://www.facebook.com/auth_platform/codesubmit/",
            "https://www.facebook.com/recover/initiate/", "https://www.facebook.com/privacy/consent/?flow=x",
        ] {
            XCTAssertEqual(destination(address), .app(URL(string: address)!), address)
        }
    }

    func testFacebookMayMoveItsOwnPageAnywhereOnFacebook() {
        for address in ["https://www.facebook.com/", "https://www.facebook.com/some_new_login_step/", "https://m.facebook.com/x"] {
            XCTAssertEqual(destination(address, isLink: false), .app(URL(string: address)!), address)
        }
        XCTAssertEqual(destination("https://example.com/", isLink: false), .browser(URL(string: "https://example.com/")!))
    }

    func testLookalikeHostsNeverOpenInTheApp() {
        for address in [
            "https://facebook.com.evil.com/messages/", "https://www.facebook.com@evil.com/messages/", "https://evilfacebook.com/login",
            "http://www.facebook.com/login", "https://messenger.com/t/1",
        ] {
            for isLink in [true, false] {
                XCTAssertEqual(destination(address, isLink: isLink), .browser(URL(string: address)!), address)
            }
        }
    }

    func testOnlyWebAndMailAddressesLeaveTheApp() {
        XCTAssertEqual(destination("mailto:alice@example.com"), .browser(URL(string: "mailto:alice@example.com")!))
        for address in [
            "file:///etc/passwd", "javascript:alert(1)", "data:text/html,x", "about:blank", "ftp://example.com/", "tel:123",
            "x-apple.systempreferences:x", "blob:https://www.facebook.com/1-2-3",
        ] {
            for isLink in [true, false] { XCTAssertEqual(destination(address, isLink: isLink), .nowhere, address) }
        }
    }

    func testUnwrapsFacebooksRedirectLinks() {
        func wrap(_ target: String, _ host: String = "l.facebook.com") -> String {
            "https://\(host)/l.php?u=\(target.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)&h=AT0x&s=1"
        }
        let target = "https://example.com/a%20b?q=1%262&r=c+d#part"
        for host in ["l.facebook.com", "lm.facebook.com", "www.facebook.com"] {
            XCTAssertEqual(destination(wrap(target, host)), .browser(URL(string: target)!), host)
        }
        XCTAssertEqual(destination(wrap(target), isLink: false), .browser(URL(string: target)!))
        XCTAssertEqual(destination(wrap(wrap(wrap(target)))), .browser(URL(string: target)!), "wrapped several times")
        XCTAssertEqual(
            destination(wrap("https://vi.wikipedia.org/wiki/Tiếng_Việt")),
            .browser(URL(string: "https://vi.wikipedia.org/wiki/Ti%E1%BA%BFng_Vi%E1%BB%87t")!)
        )
        let chat = "https://www.facebook.com/messages/t/1001/"
        XCTAssertEqual(destination(wrap(chat)), .app(URL(string: chat)!), "a wrapped link to a chat")
    }

    func testRedirectLinksWithoutAWebTargetAreLeftAlone() {
        for query in ["", "?h=x", "?u=", "?u=javascript%3Aalert(1)", "?u=file%3A%2F%2F%2Fetc%2Fpasswd", "?u=%2Fmessages%2F", "?u=https%3A%2F%2F"] {
            let address = "https://l.facebook.com/l.php" + query
            XCTAssertEqual(destination(address), .browser(URL(string: address)!), address)
        }
        // Only Facebook's own redirect page is unwrapped.
        let other = "https://l.facebook.com.evil.com/l.php?u=https%3A%2F%2Fexample.com%2F"
        XCTAssertEqual(destination(other), .browser(URL(string: other)!))
    }
}

final class ChatThreadTests: XCTestCase {
    func testParsesPlainAndEncryptedChats() throws {
        let plain = try XCTUnwrap(ChatThread(path: "/messages/t/1001/"))
        XCTAssertEqual(plain.id, "1001")
        XCTAssertFalse(plain.isEncrypted)
        XCTAssertEqual(plain.url.absoluteString, "https://www.facebook.com/messages/t/1001/")

        let encrypted = try XCTUnwrap(ChatThread(path: "/messages/e2ee/t/2002"))
        XCTAssertTrue(encrypted.isEncrypted)
        XCTAssertEqual(encrypted.path, "/messages/e2ee/t/2002/")
        XCTAssertEqual(ChatThread(path: "/messages/t/alice.example")?.id, "alice.example")
    }

    func testParsesChatsInFolders() throws {
        for path in ["/messages/marketplace/t/1001/", "/messages/archived/t/1001/", "/messages/e2ee/requests/t/1001/"] {
            let thread = try XCTUnwrap(ChatThread(path: path), path)
            XCTAssertEqual(thread.path, path)
            XCTAssertEqual(thread.url.absoluteString, "https://www.facebook.com" + path)
            XCTAssertEqual(thread.isEncrypted, path.contains("e2ee"))
            XCTAssertEqual(thread, ChatThread(path: "/messages/t/1001/"), "the same chat, wherever it is")
        }
    }

    func testReadsTheChatFromAnAddress() {
        XCTAssertEqual(ChatThread(url: URL(string: "https://www.facebook.com/messages/t/1001/?x=1#y")!)?.id, "1001")
        for address in [
            "https://www.facebook.com/messages/", "https://www.facebook.com/", "http://www.facebook.com/messages/t/1/",
            "https://facebook.com.evil.com/messages/t/1/", "https://www.facebook.com@evil.com/messages/t/1/",
        ] {
            XCTAssertNil(ChatThread(url: URL(string: address)!), address)
        }
    }

    func testRejectsAnythingThatIsNotExactlyAChatPath() {
        for path in [
            "", "/", "/messages/", "/messages/t/", "/messages/t//", "messages/t/1/", "/t/1/", "/messages/t/1/extra/",
            "/x/messages/t/1/", "/messages/t/../", "/messages/t/./", "/messages/t/1?next=evil", "/messages/t/a b/",
            "/messages/marketplace/", "/messages/somewhere/t/1/", "/messages/archived/marketplace/t/1/", "/messages/archived/e2ee/t/1/",
            "/messages/t/%2e%2e/", "//evil.com/messages/t/1/", "https://evil.com/messages/t/1/",
            "/messages/t/" + String(repeating: "1", count: 129) + "/", "/messages/t/ấ/",
        ] {
            XCTAssertNil(ChatThread(path: path), path)
        }
    }
}
