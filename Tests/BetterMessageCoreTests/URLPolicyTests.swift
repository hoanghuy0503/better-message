import BetterMessageCore
import XCTest

final class URLPolicyTests: XCTestCase {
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
            "/messages/t/%2e%2e/", "//evil.com/messages/t/1/", "https://evil.com/messages/t/1/",
            "/messages/t/" + String(repeating: "1", count: 129) + "/", "/messages/t/ấ/",
        ] {
            XCTAssertNil(ChatThread(path: path), path)
        }
    }
}
