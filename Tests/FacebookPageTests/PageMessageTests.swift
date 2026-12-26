import BetterMessageCore
@testable import FacebookPage
import XCTest

final class PageMessageTests: XCTestCase {
    func testDropsAnythingMalformed() {
        let bad: [Any] = [
            "text", 1, [String: Any](), ["kind": "cookies"], ["kind": "chatList"], ["kind": "chatList", "rows": "x"],
            ["kind": "chatList", "rows": Array(repeating: ["path": "/messages/t/1/"], count: 201)],
            ["kind": "notification", "title": "no id"], ["kind": "notification", "id": 1],
        ]
        for body in bad { XCTAssertNil(PageMessage(body: body), "\(body)") }
    }

    func testKeepsOnlyRowsWithAValidChat() {
        let message = PageMessage(body: ["kind": "chatList", "rows": [
            ["path": "/messages/t/1001/", "unread": true, "key": "a", "name": "Alice Example", "preview": "hi", "age": 3],
            ["path": "https://evil.com/messages/t/1/", "unread": true, "key": "b"],
            ["path": "/messages/t/1002/", "unread": "yes", "key": "c"],
            ["path": "/messages/t/1003/", "unread": false],
        ]])
        XCTAssertEqual(message, .chatList([ChatRow(
            thread: ChatThread(path: "/messages/t/1001/")!, isUnread: true, textKey: "a",
            name: "Alice Example", preview: "hi", ageInMinutes: 3
        )]))
    }

    func testCleansTextButKeepsEmojiAndVietnamese() {
        func title(_ text: String) -> String? {
            guard case .notification(let n) = PageMessage(body: ["kind": "notification", "id": 1, "title": text]) else { return nil }
            return n.title
        }
        XCTAssertEqual(title("  Nguyễn  Văn\nMẫu\u{0} "), "Nguyễn Văn Mẫu")
        XCTAssertEqual(title("👩‍👩‍👧 family 🏴󠁧󠁢󠁳󠁣󠁴󠁿"), "👩‍👩‍👧 family 🏴󠁧󠁢󠁳󠁣󠁴󠁿")
        XCTAssertEqual(title("Alice\u{202E}elpmaxE"), "AliceelpmaxE", "direction override removed")
        XCTAssertEqual(title(String(repeating: "x", count: 5000))?.count, 100)
    }

    func testIgnoresAChatAddressThatIsNotOne() {
        let body: [String: Any] = ["kind": "notification", "id": 1, "title": "Alice", "path": "javascript:alert(1)"]
        XCTAssertEqual(PageMessage(body: body), .notification(PageNotification(id: 1, title: "Alice", body: "")))
    }
}
