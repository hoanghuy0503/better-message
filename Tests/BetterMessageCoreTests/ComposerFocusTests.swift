import BetterMessageCore
import XCTest

final class ComposerFocusTests: XCTestCase {
    private var focus = ComposerFocus()

    private func next(isUnread: Bool, isIdle: Bool = false, isWatching: Bool = true) -> ComposerFocus.Move? {
        focus.nextMove(isUnread: isUnread, isIdle: isIdle, isWatching: isWatching)
    }

    // MARK: Moving the focus

    func testTheComposerGetsTheFocusWhenFacebookChoosesItsOwnBox() {
        XCTAssertNil(next(isUnread: false), "nothing has happened yet")
        focus.pageFocusChanged(to: .unasked)
        XCTAssertEqual(next(isUnread: false), .toComposer)
        XCTAssertNil(next(isUnread: false, isIdle: true), "only once")
    }

    func testTheUsersChoiceCounts() {
        for place in [TextFocus.messageBox, .elsewhere, .nothing] {
            focus.pageFocusChanged(to: .unasked)
            focus.pageFocusChanged(to: place)
            XCTAssertNil(next(isUnread: false), "\(place)")
        }
    }

    func testFacebookFirstMarksTheChatAsRead() {
        focus.pageFocusChanged(to: .unasked)
        XCTAssertNil(next(isUnread: true))
        XCTAssertNil(next(isUnread: true))
        XCTAssertEqual(next(isUnread: false), .toComposer)
    }

    func testANewMessageIsMarkedAsReadWhileNobodyIsWriting() {
        XCTAssertEqual(next(isUnread: true, isIdle: true), .toPage)
        XCTAssertNil(next(isUnread: true))
        XCTAssertEqual(next(isUnread: false), .toComposer)
        XCTAssertEqual(next(isUnread: true, isIdle: true), .toPage, "the same for the next message")
    }

    func testANewMessageDoesNotInterruptWriting() {
        XCTAssertNil(next(isUnread: true, isIdle: false))
        XCTAssertNil(next(isUnread: false, isIdle: false))
    }

    func testNothingIsMarkedAsReadWhileNobodyIsLooking() {
        XCTAssertNil(next(isUnread: true, isIdle: true, isWatching: false))
        XCTAssertEqual(next(isUnread: true, isIdle: true), .toPage, "the user is back")
    }

    func testAChatThatStaysUnreadDoesNotTakeTheFocusAgainAndAgain() {
        // Another chat, or a user who has come back, is a reason to try again.
        for reason in [{ $0.chatChanged() }, { $0.allowReading() }] as [(inout ComposerFocus) -> Void] {
            reason(&focus)
            XCTAssertEqual(next(isUnread: true, isIdle: true), .toPage)
            focus.composerGotFocus()
            XCTAssertNil(next(isUnread: true, isIdle: true))
        }
    }

    // MARK: Keys that arrive at the page

    private var taken: [ComposerFocus.Key] { [.text, .editing, .other].filter(focus.takes) }

    func testTypingOnThePageGoesToTheComposer() {
        XCTAssertEqual(taken, [.text], "Space still scrolls the page")
        focus.pageFocusChanged(to: .unasked)
        XCTAssertEqual(taken, [.text, .editing], "nothing may change Facebook's box")
    }

    func testAFieldThatTheUserChoseKeepsItsKeys() {
        for place in [TextFocus.messageBox, .elsewhere] {
            focus.pageFocusChanged(to: place)
            XCTAssertEqual(taken, [], "\(place)")
        }
    }

    func testTheChoiceEndsInTheComposerAndInAnotherChat() {
        for end in [{ $0.composerGotFocus() }, { $0.chatChanged() }] as [(inout ComposerFocus) -> Void] {
            for place in [TextFocus.messageBox, .elsewhere] {
                focus.pageFocusChanged(to: place)
                end(&focus)
                XCTAssertEqual(focus.place, .unasked)
            }
            focus.pageFocusChanged(to: .nothing)
            end(&focus)
            XCTAssertEqual(focus.place, .nothing)
        }
    }
}
