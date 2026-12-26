@testable import BetterMessageCore
import XCTest

final class UnreadCounterTests: XCTestCase {
    private var counter = UnreadCounter()
    private var now = Date(timeIntervalSinceReferenceDate: 0)

    private func row(_ id: Int, unread: Bool = false, muted: Bool = false) -> ChatRow {
        ChatRow(thread: ChatThread(path: "/messages/t/\(id)/")!, isUnread: unread, isMuted: muted, textKey: "")
    }

    /// Feeds one state of the chat list and returns the number on the badge.
    @discardableResult
    private func see(_ rows: [ChatRow], isAtTop: Bool = true, after seconds: TimeInterval = 1) -> Int {
        now += seconds
        counter.receive(rows, isAtTop: isAtTop, now: now)
        return counter.count
    }

    func testCountsUnreadChatsThatAreNotMuted() {
        XCTAssertEqual(counter.count, 0)
        XCTAssertEqual(see([row(1, unread: true), row(2), row(3, unread: true, muted: true), row(4, unread: true)]), 2)
    }

    func testChatsStopCountingOnceTheyAreReadOrMuted() {
        see([row(1, unread: true), row(2, unread: true), row(3, unread: true)])
        XCTAssertEqual(see([row(1), row(2, unread: true), row(3, unread: true, muted: true)]), 1)
        XCTAssertEqual(see([row(1), row(2), row(3)]), 0)
    }

    func testTheNumberStaysWhileTheListFillsUpInStages() {
        let rows = [row(1, unread: true), row(2), row(3, unread: true)]
        see(rows)
        counter.pageDidStartLoading(isMessagesPage: true)
        XCTAssertEqual(see([]), 2)
        XCTAssertEqual(see(Array(rows.prefix(2)), after: 20), 2)
        XCTAssertEqual(see(rows, after: 20), 2)
        // The same again later: only time spent missing without a break matters.
        XCTAssertEqual(see(Array(rows.prefix(2)), after: 300), 2)
    }

    func testChatsThatDoNotReturnStopCounting() {
        see([row(1, unread: true), row(2, unread: true)])
        // For example archived, or hidden by one of the list's filters.
        XCTAssertEqual(see([row(1, unread: true)]), 2)
        XCTAssertEqual(see([row(1, unread: true)], after: 60), 1)
        XCTAssertEqual(see([]), 1)
        XCTAssertEqual(see([], after: 60), 0)
    }

    func testScrollingTheListDoesNotChangeTheNumber() {
        see([row(1, unread: true), row(2), row(3, unread: true)])
        // Further down, the newest rows are gone from the page and older unread chats appear.
        XCTAssertEqual(see([row(3, unread: true), row(40, unread: true), row(41, unread: true)], isAtTop: false), 2)
        XCTAssertEqual(see([row(3), row(40, unread: true)], isAtTop: false, after: 300), 1, "one of them was read")
        XCTAssertEqual(see([row(9, unread: true)]), 2, "back at the top, where a new message has arrived")
        XCTAssertEqual(see([row(9, unread: true), row(1, unread: true), row(2), row(3)]), 2)
    }

    func testTheNumberDoesNotDependOnHowManyRowsThePageHolds() {
        let rows = (1...31).map { row($0, unread: $0 % 2 == 0) }
        let counts = [20, 23, 31].map { size in
            counter = UnreadCounter()
            return see(Array(rows.prefix(size)))
        }
        XCTAssertEqual(counts, [10, 10, 10])
    }

    func testLeavingTheMessagesPageClearsTheNumber() {
        see([row(1, unread: true)])
        counter.pageDidStartLoading(isMessagesPage: false)
        XCTAssertEqual(counter.count, 0)
    }
}
