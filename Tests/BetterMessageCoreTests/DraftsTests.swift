import BetterMessageCore
import XCTest

final class DraftsTests: XCTestCase {
    private var drafts = Drafts()
    private let alice = ChatThread(path: "/messages/t/1001/")!
    private let bob = ChatThread(path: "/messages/t/1002/")!

    private func write(_ text: String, to thread: ChatThread) {
        drafts.open(thread)
        drafts.text = text
    }

    private func submit(_ text: String, to thread: ChatThread) {
        write(text, to: thread)
        drafts.submit()
    }

    private func draft(for thread: ChatThread) -> String {
        drafts.open(thread)
        return drafts.text
    }

    /// The next message as `address: text`.
    private var next: String? { drafts.nextMessage.map { "\($0.thread.path): \($0.text)" } }

    private func finishNext(isSent: Bool) { drafts.finish(drafts.nextMessage!, isSent: isSent) }

    // MARK: One draft for each chat

    func testEveryChatKeepsItsOwnDraft() {
        write("for Alice", to: alice)
        write("for Bob", to: bob)
        XCTAssertEqual(draft(for: alice), "for Alice")
        XCTAssertEqual(draft(for: bob), "for Bob")
    }

    func testAnotherChatStartsEmpty() {
        write("for Alice", to: alice)
        XCTAssertEqual(draft(for: bob), "")
        drafts.submit()
        XCTAssertNil(next)
    }

    func testAnEncryptedChatWithTheSamePersonIsAnotherChat() {
        let encrypted = ChatThread(path: "/messages/e2ee/t/1001/")!
        write("not encrypted", to: alice)
        XCTAssertEqual(draft(for: encrypted), "")
        submit("encrypted", to: encrypted)
        XCTAssertEqual(next, "/messages/e2ee/t/1001/: encrypted")
        XCTAssertEqual(draft(for: alice), "not encrypted")
    }

    func testADraftFollowsItsChatToAnotherFolder() {
        write("for a stranger", to: ChatThread(path: "/messages/requests/t/1003/")!)
        XCTAssertEqual(draft(for: ChatThread(path: "/messages/t/1003/")!), "for a stranger")
        drafts.submit()
        XCTAssertEqual(next, "/messages/t/1003/: for a stranger")
    }

    func testWithoutAChatThereIsNothingToWriteOrSend() {
        drafts.text = "for nobody"
        XCTAssertEqual(drafts.text, "")
        write("for Alice", to: alice)
        drafts.open(nil)
        drafts.text = "for nobody"
        drafts.submit()
        XCTAssertNil(next)
        XCTAssertEqual(drafts.text, "")
        XCTAssertEqual(draft(for: alice), "for Alice")
    }

    // MARK: Sending

    func testAMessageBelongsToTheChatItWasWrittenFor() {
        write("for Bob", to: bob)
        submit("for Alice", to: alice)
        drafts.open(bob)
        XCTAssertEqual(next, "/messages/t/1001/: for Alice")
        finishNext(isSent: true)
        XCTAssertNil(next)
        XCTAssertEqual(draft(for: alice), "")
        XCTAssertEqual(draft(for: bob), "for Bob")
    }

    func testMessagesKeepTheirOrder() {
        submit("one", to: alice)
        submit("two", to: bob)
        submit("three", to: alice)
        for message in ["/messages/t/1001/: one", "/messages/t/1002/: two", "/messages/t/1001/: three"] {
            XCTAssertEqual(next, message)
            finishNext(isSent: true)
        }
        XCTAssertNil(next)
    }

    func testAMessageThatWasNotSentGoesBackToItsChat() {
        submit("for Alice", to: alice)
        write("for Bob", to: bob)
        finishNext(isSent: false)
        XCTAssertNil(next, "nothing is tried again without the user")
        XCTAssertEqual(drafts.text, "for Bob")
        XCTAssertEqual(draft(for: alice), "for Alice")
    }

    func testMessagesThatWaitedBehindItAreNotSentEither() {
        submit("one", to: alice)
        submit("two", to: alice)
        submit("for Bob", to: bob)
        write("not submitted yet", to: alice)
        finishNext(isSent: false)
        XCTAssertNil(next)
        XCTAssertEqual(draft(for: alice), "one\ntwo\nnot submitted yet")
        XCTAssertEqual(draft(for: bob), "for Bob")
    }

    func testNothingIsLeftForTheNextAccount() {
        submit("on its way", to: alice)
        let message = drafts.nextMessage!
        write("for Alice", to: alice)
        write("for Bob", to: bob)
        drafts.removeAll()
        drafts.finish(message, isSent: false)
        XCTAssertNil(next)
        XCTAssertEqual(draft(for: alice), "")
        XCTAssertEqual(draft(for: bob), "")
    }

    // MARK: The text of a message

    func testSpaceAroundAMessageIsNotSent() {
        submit("  \n\t hello  there \n\n", to: alice)
        XCTAssertEqual(drafts.nextMessage?.text, "hello  there")
        XCTAssertEqual(drafts.text, "")
        finishNext(isSent: true)
        for nothing in ["", " ", "\n", " \t\n\u{2028} "] {
            submit(nothing, to: alice)
            XCTAssertNil(next, "\(nothing.debugDescription)")
            XCTAssertEqual(drafts.text, nothing)
        }
    }

    func testEveryLineBreakBecomesAPlainOne() {
        submit("a\nb\rc\r\nd\u{2028}e\u{2029}f\n\ng", to: alice)
        XCTAssertEqual(drafts.nextMessage?.text, "a\nb\nc\nd\ne\nf\n\ng")
    }

    func testEmojiAndAccentsStayAsTheyAre() {
        // Letters with separate accents, as some Vietnamese input methods write them.
        for text in ["👨‍👩‍👧 ❤️ 👍🏽", "Tie\u{302}\u{301}ng Vie\u{323}\u{302}t", "Tiếng Việt"] {
            submit(text, to: alice)
            XCTAssertEqual(drafts.nextMessage.map { Array($0.text.unicodeScalars) }, Array(text.unicodeScalars))
            finishNext(isSent: true)
        }
    }
}
