import BetterMessageCore
@testable import FacebookPage
import XCTest

final class PageMessageTests: XCTestCase {
    func testDropsAnythingMalformed() {
        let bad: [Any] = [
            "text", 1, [String: Any](), ["kind": "cookies"], ["kind": "chatList", "isAtTop": true],
            ["kind": "chatList", "rows": "x", "isAtTop": true], ["kind": "chatList", "rows": [[String: Any]]()],
            ["kind": "chatList", "rows": Array(repeating: ["path": "/messages/t/1/"], count: 201), "isAtTop": true],
            ["kind": "notification", "body": "no title"],
            ["kind": "link"], ["kind": "link", "url": 5], ["kind": "link", "url": ""],
            ["kind": "link", "url": "https://example.com/" + String(repeating: "x", count: 10_000)], ["kind": "file"],
            ["kind": "textFocus"], ["kind": "textFocus", "place": "somewhere"],
            ["kind": "typing"], ["kind": "typing", "isVisible": "yes"],
        ]
        for body in bad { XCTAssertNil(PageMessage(body: body), "\(body)") }
    }

    func testKeepsOnlyRowsWithAValidChat() {
        let message = PageMessage(body: ["kind": "chatList", "isAtTop": false, "rows": [
            ["path": "/messages/t/1001/", "unread": true, "key": "a", "name": "Alice Example", "preview": "hi", "age": 3],
            ["path": "https://evil.com/messages/t/1/", "unread": true, "key": "b"],
            ["path": "/messages/t/1002/", "unread": "yes", "key": "c"],
            ["path": "/messages/t/1003/", "unread": false],
        ]])
        XCTAssertEqual(message, .chatList([ChatRow(
            thread: ChatThread(path: "/messages/t/1001/")!, isUnread: true, textKey: "a",
            name: "Alice Example", preview: "hi", ageInMinutes: 3
        )], isAtTop: false))
    }

    func testTakesOnlyRealTimes() {
        func sentAt(_ value: Any) -> Date? {
            let row: [String: Any] = ["path": "/messages/t/1001/", "unread": true, "key": "a", "sentAt": value]
            guard case .chatList(let rows, _) = PageMessage(body: ["kind": "chatList", "isAtTop": true, "rows": [row]])
            else { return nil }
            return rows.first?.sentAt
        }
        XCTAssertEqual(sentAt(1_766_900_000_123.0), Date(timeIntervalSince1970: 1_766_900_000.123))
        let bad: [Any] = ["1766900000123", 0.0, -5.0, Double.infinity, Double.nan, NSNull(), [1.0]]
        for value in bad { XCTAssertNil(sentAt(value), "\(value)") }
    }

    func testCleansTextButKeepsEmojiAndVietnamese() {
        func title(_ text: String) -> String? {
            guard case .notification(let n) = PageMessage(body: ["kind": "notification", "title": text]) else { return nil }
            return n.title
        }
        XCTAssertEqual(title("  Nguyễn  Văn\nMẫu\u{0} "), "Nguyễn Văn Mẫu")
        XCTAssertEqual(title("👩‍👩‍👧 family 🏴󠁧󠁢󠁳󠁣󠁴󠁿"), "👩‍👩‍👧 family 🏴󠁧󠁢󠁳󠁣󠁴󠁿")
        XCTAssertEqual(title("Alice\u{202E}elpmaxE"), "AliceelpmaxE", "direction override removed")
        XCTAssertEqual(title(String(repeating: "x", count: 5000))?.count, 100)
    }

    func testTellsWhereTypingGoes() {
        XCTAssertEqual(PageMessage(body: ["kind": "textFocus", "place": "messageBox"]), .textFocus(.messageBox))
        XCTAssertEqual(PageMessage(body: ["kind": "typing", "isVisible": true]), .typing(isVisible: true))
    }

    func testIgnoresAChatAddressThatIsNotOne() {
        let body: [String: Any] = ["kind": "notification", "title": "Alice", "path": "javascript:alert(1)"]
        XCTAssertEqual(PageMessage(body: body), .notification(PageNotification(title: "Alice", body: "")))
    }
}
