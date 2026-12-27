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
        _ thread: ChatThread, _ text: String, unread: Bool = false, muted: Bool = false, own: Bool = false, age: Int? = nil,
        sent: Date? = nil
    ) -> ChatRow {
        ChatRow(
            thread: thread, isUnread: unread, isMuted: muted, isOwnMessage: own, textKey: "key:" + text,
            name: unread ? names[thread.id]! : "", preview: unread ? text : "", ageInMinutes: age, sentAt: sent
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

    // MARK: The same message again

    /// How long the same text has to stay before it counts as sent again.
    private let wait = NotificationEngine.repeatTime
    private let lateWait = NotificationEngine.lateRepeatTime

    func testTheSameMessageAgainIsReported() {
        settle()
        let first = row(alice, "👍", unread: true, age: 0, sent: now), second = row(alice, "👍", unread: true, age: 0, sent: now + 5)
        XCTAssertEqual(see([first]), ["Alice Example: 👍"])
        XCTAssertNil(engine.nextLookAt)
        XCTAssertEqual(see([second], after: 5), [], "other text may still follow")
        XCTAssertEqual(engine.nextLookAt, now + wait)
        XCTAssertEqual(see([second], after: wait), ["Alice Example: 👍"])
        XCTAssertNil(engine.nextLookAt)
        XCTAssertEqual(see([second], after: 60), [])
    }

    func testEachRepeatIsReported() {
        settle()
        let start = now
        func ok(_ second: Double) -> [ChatRow] { [row(alice, "ok", unread: true, age: 0, sent: start + second), row(bob, "yo")] }
        XCTAssertEqual(see(ok(0)), ["Alice Example: ok"])
        XCTAssertEqual(see(ok(1.5), after: 1), [])
        XCTAssertEqual(see(ok(3), after: 1), [])
        XCTAssertEqual(engine.nextLookAt, now + wait - 1)
        XCTAssertEqual(see(ok(3), after: wait - 1), ["Alice Example: ok"])
        XCTAssertEqual(engine.nextLookAt, now + 1)
        XCTAssertEqual(see(ok(3)), ["Alice Example: ok"])
        // The next look comes late.
        see(ok(20), after: 20)
        see(ok(22), after: 2)
        XCTAssertEqual(see(ok(22), after: 60), ["Alice Example: ok", "Alice Example: ok"])
        XCTAssertEqual(see(ok(22), after: 60), [])
    }

    func testWordsFromBeforeAreReportedIfTheyWereSentAgain() {
        settle()
        let start = now
        func text(_ text: String, _ second: Double) -> [ChatRow] { [row(alice, text, unread: true, age: 0, sent: start + second)] }
        XCTAssertEqual(see(text("👍", 0)), ["Alice Example: 👍"])
        XCTAssertEqual(see(text("hello", 5), after: 5), ["Alice Example: hello"])
        XCTAssertEqual(see(text("👍", 0), after: 5), [], "the second message was unsent")
        XCTAssertEqual(see(text("hello", 15), after: 5), ["Alice Example: hello"])
        XCTAssertEqual(see(text("👍", 20), after: 5), ["Alice Example: 👍"])
        // The time comes first.
        XCTAssertEqual(see(text("👍", 25), after: 5), [])
        XCTAssertEqual(see(text("hello", 25)), ["Alice Example: hello"])
        XCTAssertNil(engine.nextLookAt)
    }

    func testTheTimeOfAMessageMayArriveBeforeItsText() {
        settle()
        see([row(group, "plan A", age: 5, sent: now - 300), row(alice, "hi")])
        // The chat was read, and turns bold with its old text.
        var sent = now
        XCTAssertEqual(see([row(group, "plan A", unread: true, age: 0, sent: sent), row(alice, "hi")]), [])
        XCTAssertEqual(see([row(group, "plan B", unread: true, age: 0, sent: sent), row(alice, "hi")]), ["Weekend Trip: plan B"])
        XCTAssertNil(engine.nextLookAt)
        // Now it is unread.
        sent = now + 10
        XCTAssertEqual(see([row(group, "plan B", unread: true, age: 0, sent: sent), row(alice, "hi")], after: 10), [])
        XCTAssertEqual(see([row(group, "plan C", unread: true, age: 0, sent: sent), row(alice, "hi")], after: 2), ["Weekend Trip: plan C"])
        XCTAssertEqual(see([row(group, "plan C", unread: true, age: 0, sent: sent), row(alice, "hi")], after: 60), [])
    }

    func testTheTextOfAMessageMayArriveBeforeItsTime() {
        settle()
        let old = now - 300
        see([row(alice, "one", age: 5, sent: old)])
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 5, sent: old)], after: 150), ["Alice Example: two"])
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 0, sent: now)]), [])
        XCTAssertNil(engine.nextLookAt)
        let again = row(alice, "two", unread: true, age: 0, sent: now + 4)
        XCTAssertEqual(see([again], after: 4), [])
        XCTAssertEqual(see([again], after: wait), ["Alice Example: two"])
    }

    func testATimeThatComesMuchLaterIsARepeat() {
        settle()
        let first = now
        see([row(alice, "one", unread: true, age: 0, sent: first)])
        // New text without a new time. The time never follows.
        XCTAssertEqual(see([row(alice, "One", unread: true, age: 0, sent: first)], after: 5), ["Alice Example: One"])
        let again = row(alice, "One", unread: true, age: 0, sent: now + 30)
        XCTAssertEqual(see([again], after: 30), [])
        XCTAssertEqual(see([again], after: wait), ["Alice Example: One"])
    }

    func testARepeatThatArrivesLateIsReported() {
        settle()
        see([row(alice, "ok", unread: true, age: 0, sent: now), row(bob, "yo")])
        // The connection is lost, but the app keeps looking.
        let sent = now + 300
        for minute in 1...30 { see([row(alice, "ok", unread: true, age: minute, sent: sent - 300), row(bob, "yo")], after: 60) }
        let again = [row(alice, "ok", unread: true, age: 25, sent: sent), row(bob, "yo")]
        XCTAssertEqual(see(again), [])
        XCTAssertEqual(see(again, after: lateWait), ["Alice Example: ok"])
    }

    func testAfterSleepTheTextHasMoreTimeToFollow() {
        settle()
        see([row(alice, "hi", unread: true, age: 0, sent: now), row(bob, "ok", unread: true, age: 0, sent: now)])
        now += 3 * 3600
        let sent = now - 3600
        let times = [row(alice, "hi", unread: true, age: 60, sent: sent), row(bob, "ok", unread: true, age: 60, sent: sent)]
        XCTAssertEqual(see(times), [])
        XCTAssertEqual(see(times, after: lateWait - 5), [])
        let texts = [row(alice, "are you up?", unread: true, age: 60, sent: sent), times[1]]
        XCTAssertEqual(see(texts), ["Alice Example: are you up?"])
        XCTAssertEqual(see(texts, after: 5), ["Bob Sample: ok"], "the same message again")
    }

    func testACorrectedTimeIsNotARepeat() {
        settle()
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0, sent: now)]), ["Alice Example: ok"])
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0, sent: now - 0.5)]), [])
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0, sent: now - 60)]), [])
        XCTAssertNil(engine.nextLookAt)
    }

    func testRepeatsAreSilentWhereMessagesAre() {
        settle()
        func rows(_ sent: Date) -> [ChatRow] {
            [row(alice, "read", age: 0, sent: sent), row(bob, "You: ok", unread: true, own: true, age: 0, sent: sent),
             row(group, "noise", unread: true, muted: true, age: 0, sent: sent), row(stranger, "seen", unread: true, age: 0, sent: sent)]
        }
        see(rows(now), open: stranger, watching: true)
        let again = rows(now + 5)
        XCTAssertEqual(see(again, after: 5, open: stranger, watching: true), [])
        // The window closes, but the user has seen it.
        XCTAssertEqual(see(again, after: wait, open: stranger), [])
        XCTAssertEqual(see(again, after: 60, open: stranger), [])
    }

    func testAChatThatIsReadInTheMeantimeIsSilent() {
        settle()
        see([row(alice, "ok", unread: true, age: 0, sent: now)])
        XCTAssertEqual(see([row(alice, "ok", unread: true, age: 0, sent: now)], after: 5), [])
        XCTAssertNotNil(engine.nextLookAt)
        XCTAssertEqual(see([row(alice, "ok", age: 0, sent: now - 5)], after: wait), [])
        XCTAssertNil(engine.nextLookAt)
    }

    func testARepeatInTheOpenChatIsReportedWhenNobodyIsLooking() {
        settle()
        XCTAssertEqual(see([row(alice, "ok", age: 0, sent: now)], open: alice, watching: true), [])
        // The page still treats the chat as read.
        var again = row(alice, "ok", age: 0, sent: now + 5)
        again.name = "Alice Example"
        again.preview = "ok"
        XCTAssertEqual(see([again], after: 5, open: alice), [])
        XCTAssertEqual(see([again], after: wait, open: alice), ["Alice Example: ok"])
        XCTAssertEqual(see([again], after: 60, open: alice), [])
    }

    func testOldMessagesThatLoadInStagesAreNotRepeats() {
        let start = now
        see([row(alice, "hi", unread: true, age: 300, sent: start - 18000), row(bob, "yo", unread: true, age: 300, sent: start - 18000)])
        // Alice has written the same again, and the page learns it only now.
        XCTAssertEqual(see([row(alice, "hi", unread: true, age: 0, sent: start - 5), row(bob, "yo", unread: true, age: 300, sent: start - 18000)]), [])
        // The same for Bob, long after everything else.
        let rows = [row(alice, "hi", unread: true, age: 0, sent: start - 5), row(bob, "yo", unread: true, age: 60, sent: start - 3600)]
        XCTAssertEqual(see(rows, after: 60), [])
        XCTAssertNil(engine.nextLookAt)
        XCTAssertEqual(see(rows, after: 60), [])
    }

    func testARepeatFoundByScrollingBackUpHasToLookRecent() {
        settle()
        see([row(alice, "ok", unread: true, age: 0, sent: now), row(bob, "yo", unread: true, age: 0, sent: now), row(group, "plan")])
        for _ in 1...10 { see([row(group, "plan")], after: 60) }
        let rows = [
            row(alice, "ok", unread: true, age: 8, sent: now - 480), row(bob, "yo", unread: true, age: 0, sent: now), row(group, "plan"),
        ]
        XCTAssertEqual(see(rows), [])
        XCTAssertEqual(see(rows, after: wait), ["Bob Sample: yo"])
        XCTAssertEqual(see(rows, after: lateWait), [])
    }

    func testATimeThatWasUnknownForAWhileIsNotARepeat() {
        settle()
        see([row(alice, "one", unread: true, age: 0, sent: now)])
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 0)], after: 60), ["Alice Example: two"])
        let sent = now
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 1, sent: sent)], after: 60), [])
        XCTAssertNil(engine.nextLookAt)
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 0, sent: sent + 90)], after: 30), [])
        XCTAssertEqual(see([row(alice, "two", unread: true, age: 0, sent: sent + 90)], after: wait), ["Alice Example: two"])
    }

    func testARepeatIsNotForgottenWhileTheListIsEmpty() {
        settle()
        see([row(alice, "ok", unread: true, age: 0, sent: now)])
        let again = row(alice, "ok", unread: true, age: 0, sent: now + 5)
        see([again], after: 5)
        XCTAssertEqual(see([], after: wait), [])
        XCTAssertNil(engine.nextLookAt, "the next look is up to the page")
        XCTAssertEqual(see([again]), ["Alice Example: ok"])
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

    func testARepeatFromBothSourcesIsReportedOnce() {
        settle()
        see([row(alice, "ok", unread: true, age: 0, sent: now)])
        notify("Alice Example", "ok", thread: alice)
        let again = row(alice, "ok", unread: true, age: 0, sent: now + 5)
        XCTAssertEqual(see([again], after: 5), [])
        notify("Alice Example", "ok", thread: alice)
        XCTAssertEqual(release().map(\.text), ["ok"])
        XCTAssertEqual(see([again], after: wait), [])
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
