@testable import BetterMessageCore
import XCTest

/// All names and messages are invented.
final class NotificationEngineTests: XCTestCase {
    private var engine = NotificationEngine()
    private var now = Date(timeIntervalSinceReferenceDate: 0)
    private let alice = ChatThread(path: "/messages/t/1001/")!
    private let bob = ChatThread(path: "/messages/t/1002/")!
    private let group = ChatThread(path: "/messages/e2ee/t/1003/")!
    private let stranger = ChatThread(path: "/messages/t/1999/")!

    private let names = ["1001": "Alice Example", "1002": "Bob Sample", "1003": "Weekend Trip", "1999": "Carol Demo"]

    private func row(
        _ thread: ChatThread, _ text: String, unread: Bool = false, muted: Bool = false, own: Bool = false, age: Int? = nil
    ) -> ChatRow {
        ChatRow(
            thread: thread, isUnread: unread, isMuted: muted, isOwnMessage: own, textKey: "key:" + text,
            name: unread ? names[thread.id]! : "", preview: unread ? text : "", ageInMinutes: age
        )
    }

    /// Feeds one state of the chat list and returns "sender: text" for each alert.
    @discardableResult
    private func see(_ rows: [ChatRow], after seconds: TimeInterval = 1, open: ChatThread? = nil, watching: Bool = false) -> [String] {
        now += seconds
        return engine.receive(rows, attention: Attention(openThread: open, isWatching: watching), now: now)
            .map { "\($0.sender): \($0.text)" }
    }

    /// The app has been running for a while and every chat has been read.
    private func settle() {
        see([row(alice, "hi"), row(bob, "yo"), row(group, "plan")])
        now += 60
    }

    // MARK: Launch

    func testOldUnreadMessagesAtLaunchAreSilent() {
        XCTAssertEqual(see([row(alice, "old", unread: true, age: 0), row(bob, "yo")]), [])
        XCTAssertEqual(see([row(alice, "old", unread: true, age: 1), row(bob, "yo")], after: 60), [])
    }

    func testChatsThatLoadInStagesAreSilent() {
        see([row(bob, "yo")])
        // A pinned chat appears on top, then an encrypted preview is filled in late.
        XCTAssertEqual(see([row(alice, "…", unread: true, age: 1), row(bob, "yo")]), [])
        XCTAssertEqual(see([row(alice, "old", unread: true, age: 1), row(bob, "yo")]), [])
        XCTAssertEqual(see([row(alice, "old", unread: true, age: 5), row(bob, "yo")], after: 240), [])
    }

    func testMessageArrivingWhileTheListSettlesIsReported() {
        see([row(alice, "hi"), row(bob, "yo")])
        XCTAssertEqual(see([row(bob, "new", unread: true), row(alice, "hi")]), ["Bob Sample: new"])
    }

    // MARK: New messages

    func testNewMessageIsReportedOnce() {
        settle()
        let rows = [row(bob, "lunch?", unread: true, age: 0), row(alice, "hi"), row(group, "plan")]
        XCTAssertEqual(see(rows), ["Bob Sample: lunch?"])
        XCTAssertEqual(see(rows), [])
        // The time label changes every minute.
        XCTAssertEqual(see([row(bob, "lunch?", unread: true, age: 1), row(alice, "hi"), row(group, "plan")], after: 60), [])
    }

    func testEachFurtherMessageIsReported() {
        settle()
        XCTAssertEqual(see([row(alice, "one", unread: true)]), ["Alice Example: one"])
        XCTAssertEqual(see([row(alice, "two", unread: true)]), ["Alice Example: two"])
    }

    func testMessagesThatArriveTogetherAreReportedOldestFirst() {
        settle()
        let rows = [row(bob, "second", unread: true, age: 0), row(alice, "first", unread: true, age: 0), row(group, "plan")]
        XCTAssertEqual(see(rows), ["Alice Example: first", "Bob Sample: second"])
    }

    func testTextThatChangesBackIsNotReportedAgain() {
        settle()
        see([row(alice, "one", unread: true)])
        see([row(alice, "two", unread: true)])
        XCTAssertEqual(see([row(alice, "one", unread: true)]), [], "the second message was unsent")
        for _ in 1...30 { see([row(alice, "one", unread: true)]) }
        XCTAssertEqual(see([row(alice, "two", unread: true)]), [])
    }

    func testSameWordsAgainAfterReadingAreReported() {
        settle()
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0)]), ["Alice Example: ok"])
        see([row(alice, "ok", age: 1)])
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0)], after: 300), ["Alice Example: ok"])
    }

    func testMarkingAnOldChatAsUnreadIsSilent() {
        settle()
        XCTAssertEqual(see([row(alice, "hi", unread: true, age: 180), row(bob, "yo"), row(group, "plan")]), [])
    }

    func testTextAndBoldStyleArrivingSeparatelyAreOneMessage() {
        settle()
        XCTAssertEqual(see([row(alice, "new")]), [])
        XCTAssertEqual(see([row(alice, "new", unread: true)]), ["Alice Example: new"])
        XCTAssertEqual(see([row(alice, "new", unread: true)]), [])
    }

    // MARK: New words for an old message

    func testAnOldMessageWithNewWordsIsSilent() {
        see([row(alice, "You missed an audio call from Alice Example.", unread: true, age: 60), row(bob, "yo")])
        // Well after the list has settled.
        XCTAssertEqual(see([row(alice, "You missed an audio call from Alice.", unread: true, age: 60), row(bob, "yo")], after: 30), [])
        XCTAssertEqual(see([row(alice, "You missed an audio call from Alice.", unread: true, age: 120), row(bob, "yo")], after: 60), [])
        XCTAssertEqual(see([row(alice, "call me back", unread: true, age: 0), row(bob, "yo")], after: 60), ["Alice Example: call me back"])
    }

    func testAnOldMessageWithNewWordsIsSilentInTheOpenChat() {
        see([row(alice, "hi", age: 180), row(bob, "yo")], open: alice)
        now += 60
        var message = row(alice, "hi there", age: 180)
        message.name = "Alice Example"
        message.preview = "hi there"
        XCTAssertEqual(see([message, row(bob, "yo")], open: alice), [])
    }

    func testMessagesThatArriveLateAreReported() {
        see([row(alice, "first", unread: true, age: 180), row(bob, "yo", age: 1440)])
        now += 30
        // Without a connection for a while: the message is old, but younger than the one before.
        XCTAssertEqual(see([row(alice, "second", unread: true, age: 25), row(bob, "yo", age: 1440)]), ["Alice Example: second"])
        // As old as the last one, going by its label, but it moved its chat up.
        XCTAssertEqual(
            see([row(bob, "third", unread: true, age: 1440), row(alice, "second", unread: true, age: 25)]), ["Bob Sample: third"])
    }

    func testMessagesOfTheSameAgeAfterSleepAreAllReported() {
        settle()
        now += 2 * 3600
        XCTAssertEqual(see([row(alice, "first", unread: true, age: 60), row(bob, "yo")]), ["Alice Example: first"])
        XCTAssertEqual(see([row(alice, "second", unread: true, age: 60), row(bob, "yo")]), ["Alice Example: second"])
        XCTAssertEqual(see([row(alice, "third", unread: true, age: 60), row(bob, "yo")]), ["Alice Example: third"])
    }

    func testNewWordsWhoseLabelIsLateAreReportedOnce() {
        see([row(alice, "first", unread: true, age: 180), row(bob, "yo")])
        now += 30
        XCTAssertEqual(see([row(alice, "second", unread: true, age: 180), row(bob, "yo")]), [])
        XCTAssertEqual(see([row(alice, "second", unread: true, age: 0), row(bob, "yo")]), ["Alice Example: second"])
        XCTAssertEqual(see([row(alice, "second", unread: true, age: 1), row(bob, "yo")], after: 60), [])
    }

    // MARK: Chats seen for the first time

    func testMessageFromANewChatIsReported() {
        settle()
        XCTAssertEqual(see([row(stranger, "hello", unread: true, age: 0), row(alice, "hi"), row(bob, "yo")]), ["Carol Demo: hello"])
    }

    func testNewChatWithoutATimeLabelIsJudgedByItsPosition() {
        settle()
        XCTAssertEqual(see([row(stranger, "hello", unread: true), row(alice, "hi")]), ["Carol Demo: hello"])
    }

    func testOldUnreadChatsRevealedByScrollingAreSilent() {
        settle()
        XCTAssertEqual(see([row(alice, "hi"), row(bob, "yo"), row(stranger, "old", unread: true)]), [])
        XCTAssertEqual(see([row(stranger, "old", unread: true)]), [])
    }

    func testOldUnreadChatsRevealedByAFilterAreSilent() {
        settle()
        XCTAssertEqual(see([row(stranger, "old", unread: true, age: 4320), row(alice, "hi")]), [])
    }

    func testMessageReceivedDuringSleepIsReported() {
        settle()
        let rows = [row(stranger, "are you up?", unread: true, age: 120), row(alice, "hi")]
        XCTAssertEqual(see(rows, after: 3 * 3600), ["Carol Demo: are you up?"])
    }

    // MARK: Messages that must stay silent

    func testMutedChatsAndOwnMessagesAreSilent() {
        settle()
        XCTAssertEqual(see([row(group, "noise", unread: true, muted: true)]), [])
        XCTAssertEqual(see([row(alice, "You: hi", unread: true, own: true)]), [])
    }

    func testTheChatBeingReadIsSilentEvenAfterTheWindowCloses() {
        settle()
        XCTAssertEqual(see([row(alice, "new", unread: true)], open: alice, watching: true), [])
        XCTAssertEqual(see([row(alice, "new")], open: alice, watching: false), [])
        XCTAssertEqual(see([row(alice, "new", unread: true)], after: 60, open: alice, watching: false), [])
    }

    func testOtherChatsAreReportedWhileOneIsBeingRead() {
        settle()
        XCTAssertEqual(see([row(bob, "new", unread: true)], open: alice, watching: true), ["Bob Sample: new"])
    }

    func testOpenChatIsReportedWhenNobodyIsLooking() {
        settle()
        XCTAssertEqual(see([row(alice, "new", unread: true)], open: alice), ["Alice Example: new"])
    }

    func testOpenChatThatNeverTurnsBoldIsStillReportedOnce() {
        settle()
        var message = row(alice, "new")
        message.name = "Alice Example"
        message.preview = "new"
        XCTAssertEqual(see([message], open: alice), ["Alice Example: new"])
        XCTAssertEqual(see([message], open: alice), [])
        XCTAssertEqual(see([row(alice, "new", unread: true, age: 0)], open: alice), [], "bold style arrived late")
        message.isOwnMessage = true
        message.textKey = "key:You: reply"
        XCTAssertEqual(see([message], open: alice), [], "sent from the phone")
    }

    /// Facebook words a missed call differently once the chat counts as read, even if nobody has looked at it.
    func testAMissedCallIsReportedOnce() {
        settle()
        let missed = row(alice, "Missed call", unread: true, age: 1)
        XCTAssertEqual(see([missed], open: alice), ["Alice Example: Missed call"])
        var read = row(alice, "You missed an audio call from Alice.", own: true, age: 1)
        read.name = "Alice Example"
        read.preview = "You missed an audio call from Alice."
        XCTAssertEqual(see([read], open: alice), [])
        XCTAssertEqual(see([missed], after: 60, open: alice), ["Alice Example: Missed call"], "the next call")
    }

    // MARK: Reload

    func testReloadDoesNotRepeatMessages() {
        settle()
        let rows = [row(alice, "new", unread: true, age: 0), row(bob, "yo")]
        XCTAssertEqual(see(rows), ["Alice Example: new"])
        engine.pageDidStartLoading()
        XCTAssertEqual(see([]), [])
        XCTAssertEqual(see([row(alice, "new", age: 0), row(bob, "yo")]), [], "bold style not loaded yet")
        XCTAssertEqual(see(rows), [])
        XCTAssertEqual(see(rows, after: 60), [])
    }

    func testMessageReceivedDuringAReloadIsReported() {
        settle()
        engine.pageDidStartLoading()
        XCTAssertEqual(see([row(bob, "missed me?", unread: true), row(alice, "hi"), row(group, "plan")]), ["Bob Sample: missed me?"])
    }

    // MARK: The page's own notifications

    private func notify(_ title: String, _ body: String, thread: ChatThread? = nil, after seconds: TimeInterval = 0.1) {
        now += seconds
        engine.receive(PageNotification(title: title, body: body, thread: thread), now: now)
    }

    private func release(after seconds: TimeInterval = NotificationEngine.holdTime, attention: Attention = Attention()) -> [MessageAlert] {
        now += seconds
        return engine.releaseHeldNotifications(attention: attention, now: now)
    }

    func testListThenPageIsOneAlert() {
        settle()
        XCTAssertEqual(see([row(alice, "new", unread: true)]), ["Alice Example: new"])
        notify("Alice Example", "new")
        XCTAssertEqual(release(), [])
    }

    func testPageThenListIsOneAlert() {
        settle()
        notify("Alice Example", "new")
        XCTAssertEqual(release(after: 0.5), [], "still waiting for the list")
        XCTAssertEqual(see([row(alice, "new", unread: true)], after: 0.5), ["Alice Example: new"])
        XCTAssertEqual(release(), [])
    }

    func testListReportingLateIsNotASecondAlert() {
        settle()
        notify("Alice Example", "new", thread: alice)
        XCTAssertEqual(release(), [MessageAlert(sender: "Alice Example", text: "new", thread: alice)])
        XCTAssertEqual(see([row(alice, "new", unread: true)], after: 5), [])
        XCTAssertEqual(see([row(alice, "another", unread: true)], after: 5), ["Alice Example: another"])
    }

    func testSeveralMessagesFromBothSourcesAreReportedOnceEach() {
        settle()
        var alerts: [String] = []
        for text in ["one", "two", "three"] {
            alerts += see([row(alice, text, unread: true)])
            notify("Alice Example", text)
            alerts += release().map { "page: \($0.text)" }
        }
        XCTAssertEqual(alerts, ["Alice Example: one", "Alice Example: two", "Alice Example: three"])
    }

    func testPageNotificationAloneIsShown() {
        settle()
        notify("Carol Demo", "hello")
        XCTAssertEqual(release(), [MessageAlert(sender: "Carol Demo", text: "hello", thread: nil)])
        XCTAssertEqual(release(), [], "released only once")
    }

    func testPageCannotOverrideAMutedOrWatchedChat() {
        settle()
        see([row(group, "noise", unread: true, muted: true)])
        notify("Weekend Trip", "Dan: noise")
        XCTAssertEqual(release(), [])
        notify("Alice Example", "new", thread: alice)
        XCTAssertEqual(release(attention: Attention(openThread: alice, isWatching: true)), [])
    }

    func testMatchingUsesWholeWords() {
        let short = ChatRow(thread: alice, isUnread: true, textKey: "k", name: "An", preview: "ok")
        XCTAssertFalse(NotificationEngine.isSameMessage(short, PageNotification(title: "Anna Lan", body: "look")))
        XCTAssertTrue(NotificationEngine.isSameMessage(short, PageNotification(title: "Tin nhắn mới từ An", body: "")))
        let empty = ChatRow(thread: alice, isUnread: true, textKey: "k", name: "", preview: "👍")
        XCTAssertFalse(NotificationEngine.isSameMessage(empty, PageNotification(title: "Bob Sample", body: "👍")))
    }

    // MARK: Rows that leave the page and return

    func testMessagesFoundByScrollingBackUpHaveToLookRecent() {
        settle()
        // While the list is scrolled down, the newest chats are not on the page.
        for _ in 1...10 { see([row(group, "plan")], after: 60) }
        let rows = [row(alice, "earlier", unread: true, age: 8), row(bob, "just now", unread: true, age: 0), row(group, "plan")]
        XCTAssertEqual(see(rows), ["Bob Sample: just now"])
        XCTAssertEqual(see(rows), [])
    }

    func testAMessageAlreadyShownForThePageIsNotRepeatedWhenItsRowReturns() {
        settle()
        see([row(group, "plan")])
        notify("Alice Example", "lunch?")
        XCTAssertEqual(release().map(\.text), ["lunch?"])
        see([row(group, "plan")], after: 60)
        XCTAssertEqual(see([row(alice, "lunch?", unread: true, age: 1), row(bob, "yo"), row(group, "plan")], after: 30), [])
    }

    // MARK: List order

    func testOvertakersIgnorePinnedChatsOnTop() {
        let rows = [row(alice, "pinned"), row(group, "new"), row(bob, "yo")]
        XCTAssertEqual(NotificationEngine.overtakers(in: rows, previousOrder: [alice, bob, group]), [group])
        XCTAssertEqual(NotificationEngine.overtakers(in: rows, previousOrder: [alice, group, bob]), [])
        XCTAssertEqual(NotificationEngine.overtakers(in: rows, previousOrder: [alice, bob]), [group])
    }
}
