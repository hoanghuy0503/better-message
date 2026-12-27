import AppKit
@testable import BetterMessage
import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

/// The private composer below the page, in the app's own window.
@MainActor
final class ComposerTests: XCTestCase {
    private let alice = "/messages/t/1001/"
    private let bob = "/messages/t/1002/"

    // MARK: Writing and sending

    func testNobodyLearnsAboutTheTextBeforeEnter() async throws {
        let app = try await TestApp(chat: alice)
        app.type("hello")
        try await Task.sleep(for: .milliseconds(200))
        let typed = try await app.typed
        XCTAssertEqual(typed, 0)
        app.press("\r")
        XCTAssertEqual(app.text, "", "there is room for the next message at once")
        try await app.waitUntilSent(["1001: hello"])
    }

    func testMessagesThatAreWrittenQuicklyAllArrive() async throws {
        let app = try await TestApp(chat: alice)
        for text in ["one", "two", "three"] {
            app.type(text)
            app.press("\r")
        }
        app.type("four")
        try await app.waitUntilSent(["1001: one", "1001: two", "1001: three"])
        XCTAssertEqual(app.text, "four")
    }

    func testShiftAndEnterStartANewLine() async throws {
        let app = try await TestApp(chat: alice)
        app.type("one")
        for (modifiers, key) in [(NSEvent.ModifierFlags.shift, "\r"), (.option, "\r"), (.control, "\r"), (.shift, "\u{3}")] {
            app.press(key, modifiers)
        }
        app.type("two")
        XCTAssertEqual(app.text, "one\n\n\n\ntwo")
        app.press("\u{3}")
        try await app.waitUntilSent(["1001: one\n\n\n\ntwo"])
    }

    /// The way Vietnamese input methods work: the word stays marked until Enter or a space confirms it.
    func testAnEnterThatConfirmsAWordDoesNotSend() async throws {
        let app = try await TestApp(chat: alice)
        app.type("chào ")
        app.compose("tiế")
        app.press("\r")
        try await Task.sleep(for: .milliseconds(200))
        let typed = try await app.typed
        XCTAssertEqual(typed, 0)
        XCTAssertEqual(app.text, "chào tiế", "and no new line either")
        app.confirm("tiếng")
        app.press("\r")
        try await app.waitUntilSent(["1001: chào tiếng"])

        // Shift+Enter has nothing to do with sending, so it does both at once.
        app.compose("Việt")
        app.press("\r", .shift)
        XCTAssertTrue(app.text.contains("\n"))
    }

    func testAnUnfinishedWordStaysInItsChat() async throws {
        let app = try await TestApp(chat: alice)
        app.compose("tiế")
        try await app.open(bob)
        XCTAssertEqual(app.text, "")
        XCTAssertFalse(app.composer.field.hasMarkedText())
        try await app.open(alice)
        XCTAssertEqual(app.text, "tiế")
    }

    func testAnUnfinishedWordSurvivesAProblem() async throws {
        let app = try await TestApp(chat: alice)
        try await app.test.run("refusesMessages = true; 0")
        app.type("one")
        app.press("\r")
        app.type("two ")
        app.compose("tiế")
        try await app.waitForHint("did not take the text")
        XCTAssertEqual(app.text, "one\ntwo tiế")
    }

    func testAnEmptyMessageIsNotSent() async throws {
        let app = try await TestApp(chat: alice)
        app.press("\r")
        app.type("  ")
        app.press("\r")
        try await Task.sleep(for: .milliseconds(200))
        let sent = try await app.sent, typed = try await app.typed
        XCTAssertEqual(sent, [])
        XCTAssertEqual(typed, 0)
        XCTAssertEqual(app.text, "  ")
    }

    /// WebKit gives a key press back to the window if the page has no use for it, for example during a reload.
    func testTheAppsOwnEnterDoesNotSubmitTheNextText() async throws {
        let app = try await TestApp(chat: alice)
        app.type("one")
        app.press("\r")
        try await app.waitUntilSent(["1001: one"])
        app.type("not finished")
        let enter = try XCTUnwrap(app.test.page.messageBox.enter)
        app.composer.field.keyDown(with: enter)
        XCTAssertEqual(app.text, "not finished")
        try await Task.sleep(for: .milliseconds(200))
        let sent = try await app.sent
        XCTAssertEqual(sent, ["1001: one"])
    }

    // MARK: Pictures and files

    func testAPastedPictureWaitsInFacebooksBox() async throws {
        let app = try await TestApp(chat: alice)
        var pastes = 0
        app.test.page.paste = { pastes += 1 }
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        clipboard.declareTypes([.png], owner: nil)
        app.composer.field.clipboard = clipboard
        app.type("look")
        try await app.test.run("document.activeElement.blur(); 0")
        app.composer.field.paste(nil)
        try await app.test.waitUntil { pastes == 1 }
        let place = try await app.test.run("document.activeElement.getAttribute('role')") as? String
        XCTAssertEqual(place, "textbox")
        XCTAssertFalse(app.pageHasFocus)
        XCTAssertEqual(app.text, "look")
        let sent = try await app.sent
        XCTAssertEqual(sent, [])

        try await app.open(bob, "{ hasBox: false }")
        app.composer.field.paste(nil)
        try await app.waitForHint("could not be found")
        XCTAssertEqual(pastes, 1)
    }

    func testWhatCountsAsAFile() {
        for (what, types, isFile) in [
            ("a screenshot", [.png], true),
            ("a copied picture", [.tiff, .png], true),
            ("a picture from a web page", [.tiff, .URL, .string], true),
            ("a copied file", [.fileURL, .string, .tiff], true),
            ("text", [.string], false),
            ("text with a format", [.rtf, .string], false),
            ("a link", [.URL, .string], false),
            ("cells from a table", [.string, .html, .png], false),
            ("nothing", [], false),
        ] as [(String, [NSPasteboard.PasteboardType], Bool)] {
            let clipboard = NSPasteboard.withUniqueName()
            clipboard.declareTypes(types, owner: nil)
            XCTAssertEqual(clipboard.holdsFile, isFile, what)
            clipboard.releaseGlobally()
        }
    }

    // MARK: Drafts and chats

    func testEveryChatHasItsOwnDraft() async throws {
        let app = try await TestApp(chat: alice)
        app.type("for Alice")
        try await app.open(bob)
        XCTAssertEqual(app.text, "")
        app.type("for Bob")
        app.press("\r")
        try await app.waitUntilSent(["1002: for Bob"])
        try await app.open(alice)
        XCTAssertEqual(app.text, "for Alice")
    }

    func testAMessageGoesBackToItsChatIfAnotherOneOpens() async throws {
        for hasPressedEnter in [false, true] {
            let app = try await TestApp(chat: alice)
            try await app.test.run("refusesMessages = true; 0")
            app.type("for Alice")
            app.press("\r")
            app.type("later")
            if hasPressedEnter { try await app.test.waitUntil { await (try? app.test.run("refused")) as? Int == 1 } }
            try await app.open(bob)
            try await app.waitForHint("another chat opened")
            XCTAssertEqual(app.text, "")
            let sent = try await app.sent
            XCTAssertEqual(sent, [])
            try await app.open(alice)
            XCTAssertEqual(app.text, "for Alice\nlater")
            XCTAssertFalse(app.hint.contains("Not sent"))
        }
    }

    func testAProblemKeepsTheTextAndSaysWhatHappened() async throws {
        let app = try await TestApp(chat: alice)
        try await app.open(bob, "{ text: 'written before' }")
        app.type("hello")
        app.press("\r")
        try await app.waitForHint("already something in Facebook's own box")
        XCTAssertEqual(app.text, "hello")
        app.type("!")
        XCTAssertTrue(app.hint.contains("Not sent"), "still visible while the user goes on writing")

        try await app.open(bob, "{ hasBox: false }")
        app.press("\r")
        try await app.waitForHint("could not be found")

        try await app.open(bob)
        app.press("\r")
        XCTAssertFalse(app.hint.contains("Not sent"))
        try await app.waitUntilSent(["1002: hello!"])
        let written = try await app.test.run("typed") as? Int
        XCTAssertEqual(written, 1, "nothing was typed during the failed attempts")
    }

    func testUndoStaysInsideTheChat() async throws {
        let app = try await TestApp(chat: alice)
        app.type("for Alice")
        try await Task.sleep(for: .milliseconds(20))
        let undo = try XCTUnwrap(app.composer.field.undoManager)
        XCTAssertNotIdentical(undo, app.test.page.webView.undoManager)
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        XCTAssertEqual(app.text, "")
        undo.redo()
        XCTAssertEqual(app.text, "for Alice")
        try await app.open(bob)
        XCTAssertFalse(undo.canUndo || undo.canRedo)
    }

    func testDraftsAreGoneOnceSomeoneElseCouldLogIn() async throws {
        let app = try await TestApp(chat: alice)
        app.type("for Alice")
        try await app.test.load(address: "https://www.facebook.com/login/", html: "<input name=\"email\">")
        XCTAssertTrue(app.composer.isHidden)
        try await app.test.load(address: "https://www.facebook.com\(alice)")
        try await app.open(alice)
        XCTAssertFalse(app.composer.isHidden)
        XCTAssertEqual(app.text, "")
    }

    func testDraftsSurviveAReload() async throws {
        let app = try await TestApp(chat: alice)
        app.type("for Alice")
        try await app.test.load(address: "https://www.facebook.com\(alice)")
        XCTAssertEqual(app.text, "for Alice")
    }

    // MARK: Visibility

    func testItOnlyShowsBelowAnOpenChat() async throws {
        let app = try await TestApp(chat: nil)
        XCTAssertTrue(app.composer.isHidden)
        try await app.open(alice)
        XCTAssertFalse(app.composer.isHidden)
        app.type("hello")

        app.composer.update(isOn: false)
        XCTAssertTrue(app.composer.isHidden)
        XCTAssertTrue(app.pageHasFocus)
        app.composer.update(isOn: true)
        XCTAssertFalse(app.pageHasFocus, "the user has just asked for it")
        XCTAssertEqual(app.text, "hello")

        for elsewhere in ["/messages/requests/", "/messenger_media/?attachment_id=5&thread_id=1001"] {
            try await app.test.run("history.pushState(null, '', '\(elsewhere)'); 0")
            try await app.test.waitUntil { app.composer.isHidden }
            try await app.test.run("history.pushState(null, '', '\(alice)'); 0")
            try await app.test.waitUntil { !app.composer.isHidden }
            XCTAssertEqual(app.text, "hello")
        }
    }

    func testThePageMakesRoom() async throws {
        let app = try await TestApp(chat: nil)
        let page = app.test.page.webView, height = app.window.contentView!.bounds.height
        func layout() -> (page: CGFloat, composer: CGFloat) {
            app.window.layoutIfNeeded()
            return (page.frame.height, app.composer.frame.height)
        }
        XCTAssertEqual(layout().page, height)
        XCTAssertFalse(app.window.isRestorable, "macOS would save its state to disk")
        try await app.open(alice)
        let small = layout()
        XCTAssertEqual(small.page + small.composer, height)
        XCTAssertEqual(page.frame.width, app.window.contentView!.bounds.width)
        app.press("\r", .shift)
        let larger = layout()
        XCTAssertGreaterThan(larger.composer, small.composer + 10)
        XCTAssertEqual(larger.page + larger.composer, height)
        for _ in 0..<50 { app.press("\r", .shift) }
        XCTAssertLessThan(layout().composer, 250, "a long text scrolls")
    }

    // MARK: Keyboard focus

    func testFacebookCannotTakeTheKeyboard() async throws {
        let app = try await TestApp(chat: alice)
        for _ in 0..<3 {
            try await app.test.run("document.activeElement.blur(); document.querySelector('[role=textbox]').focus(); 0")
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertFalse(app.pageHasFocus)
        }
    }

    func testAnUnreadChatIsMarkedAsReadBeforeTheComposerGetsTheFocus() async throws {
        let app = try await TestApp(chat: nil)
        app.window.giveFocusToPage()
        try await app.showChats(unread: true)
        try await app.test.run("openChat('\(alice)'); 0")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(app.pageHasFocus)
        try await app.showChats(unread: false)
        XCTAssertFalse(app.pageHasFocus)
    }

    func testANewMessageIsMarkedAsReadUnlessTheUserIsWriting() async throws {
        let app = try await TestApp(chat: alice)
        try await app.showChats(unread: true)
        XCTAssertTrue(app.pageHasFocus)
        try await app.showChats(unread: false)
        XCTAssertFalse(app.pageHasFocus)

        app.type("hello")
        try await app.showChats(unread: true)
        XCTAssertFalse(app.pageHasFocus)
        // Once the message is sent, the user is not writing any more.
        app.press("\r")
        try await app.waitUntilSent(["1001: hello"])
        try await app.test.waitUntil { app.pageHasFocus }

        // The same if the user goes on before Facebook has marked anything as read.
        app.type("again")
        XCTAssertFalse(app.pageHasFocus)
        app.press("\r")
        try await app.waitUntilSent(["1001: hello", "1001: again"])
        try await app.test.waitUntil { app.pageHasFocus }
    }

    /// The app cannot see whether they are unread.
    func testChatsInFoldersWorkAndGetTimeToBeMarkedAsRead() async throws {
        let app = try await TestApp(chat: alice)
        try await app.open("/messages/marketplace/t/1003/")
        XCTAssertFalse(app.composer.isHidden)
        try await app.test.waitUntil { app.pageHasFocus }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(app.pageHasFocus)
        try await app.test.waitUntil { !app.pageHasFocus }
        app.type("Is it still available?")
        app.press("\r")
        try await app.waitUntilSent(["1003: Is it still available?"])
        try await app.click("[role=textbox]")
        try await app.waitForHint("You are in Facebook's own box")
    }

    /// An element that is removed loses the focus without any event.
    func testTypingGoesToTheFieldAfterADialogHasClosed() async throws {
        let app = try await TestApp(chat: alice)
        try await app.test.waitUntil { !app.pageHasFocus }
        try await app.test.run("""
            document.body.insertAdjacentHTML('beforeend',
              '<div role="dialog" id="question" style="position: fixed; top: 100px"><input></div>'); 0
            """)
        try await app.click("#question input")
        try await app.test.waitUntil { await (try? app.test.run("document.activeElement.matches('#question input')")) as? Bool == true }
        app.type("a")
        XCTAssertEqual(app.text, "", "the dialog has the keyboard")
        try await app.test.run("document.getElementById('question').remove(); 0")
        try await app.test.waitUntil { app.type("b"); return app.text.hasPrefix("b") }
    }

    func testNothingIsMarkedAsReadWhileTheUserIsAway() async throws {
        let app = try await TestApp(chat: alice)
        app.window.isInFront = false
        try await app.showChats(unread: true)
        XCTAssertFalse(app.pageHasFocus)
        app.window.isInFront = true
        XCTAssertTrue(app.pageHasFocus)

        // A window that was closed gets the focus first and becomes visible a moment later.
        app.window.isInFront = false
        app.window.makeFirstResponder(app.composer.field)
        app.window.isVisibleToUser = false
        app.window.isInFront = true
        XCTAssertFalse(app.pageHasFocus)
        app.window.isVisibleToUser = true
        XCTAssertTrue(app.pageHasFocus)
    }

    func testTypingOnThePageGoesToTheComposer() async throws {
        let app = try await TestApp(chat: alice)
        app.window.giveFocusToPage()
        app.type("a")
        XCTAssertFalse(app.pageHasFocus)
        XCTAssertEqual(app.text, "a")
        // Facebook's box has the focus on the page, but the user did not choose it.
        for key in [" ", "\u{7f}", "\r"] {
            app.window.giveFocusToPage()
            app.press(key)
            XCTAssertFalse(app.pageHasFocus)
            XCTAssertEqual(app.text, "a")
        }
        app.window.giveFocusToPage()
        app.press("\u{1b}")
        XCTAssertTrue(app.pageHasFocus, "Escape is for the page")
        try await Task.sleep(for: .milliseconds(200))
        let sent = try await app.sent, typed = try await app.typed
        XCTAssertEqual(sent, [])
        XCTAssertEqual(typed, 0)
    }

    func testPastingOnThePageGoesToTheComposer() async throws {
        let app = try await TestApp(chat: alice)
        app.window.giveFocusToPage()
        // This is how AppKit offers a command to the window before the menu gets it.
        XCTAssertTrue(app.window.performKeyEquivalent(with: .press("c", .command)))
        XCTAssertTrue(app.pageHasFocus, "the page looks at every other command itself")
        XCTAssertFalse(app.window.performKeyEquivalent(with: .press("v", .command)), "the menu does the rest")
        XCTAssertFalse(app.pageHasFocus)
        XCTAssertEqual(app.text, "")

        try await app.click("[role=textbox]")
        try await app.waitForHint("You are in Facebook's own box")
        XCTAssertTrue(app.window.performKeyEquivalent(with: .press("v", .command)))
        XCTAssertTrue(app.pageHasFocus, "unless the user chose Facebook's box")
    }

    func testFacebooksOwnBoxWarns() async throws {
        let app = try await TestApp(chat: alice)
        XCTAssertTrue(app.hint.contains("when you type in its own box above, but not here"))
        try await app.click("[role=textbox]")
        try await app.waitForHint("You are in Facebook's own box")
        XCTAssertTrue(app.pageHasFocus)
        app.type("x")
        try await app.test.waitUntil { await (try? app.typed) == 1 }
        XCTAssertEqual(app.text, "")

        app.window.makeFirstResponder(app.composer.field)
        XCTAssertFalse(app.hint.contains("You are in"))
        // From now on, Facebook may move the focus there as often as it likes.
        try await app.test.run("document.activeElement.blur(); document.querySelector('[role=textbox]').focus(); 0")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(app.hint.contains("You are in"))
    }

    func testOtherTextFieldsKeepTheKeyboard() async throws {
        let app = try await TestApp(chat: alice)
        try await app.test.run("""
            document.body.insertAdjacentHTML('beforeend', `
              <div role="dialog" id="pin" style="position: fixed; top: 100px"><input><div tabindex="0">1</div></div>
              <div role="textbox" contenteditable="true" id="old" style="position: fixed; top: 200px">An old message</div>`); 0
            """)
        for field in ["#pin input", "#pin div", "#old"] {
            app.window.giveFocusToPage()
            try await app.test.run("document.querySelector('\(field)').focus(); 0")
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertTrue(app.pageHasFocus, field)
            app.type("1")
            XCTAssertEqual(app.text, "", field)
        }
        let pin = try await app.test.run("document.querySelector('#pin input').value") as? String
        XCTAssertEqual(pin, "1")
    }
}

/// The app without its menu and settings, showing an invented page.
@MainActor
private final class TestApp {
    let test: TestPage
    let composer: PrivateComposer
    let window: TestWindow

    init(chat: String?) async throws {
        test = try await TestPage()
        composer = PrivateComposer(page: test.page)
        window = TestWindow(page: test.page.webView, composer: composer)
        test.page.onAddressChange = { [composer] in composer.update(isOn: true) }
        composer.update(isOn: true)
        window.isInFront = true
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'Old' }, { id: 1002, name: 'Bob Example', text: 'Old' }")
        guard let chat else { return }
        try await open(chat)
        try await test.waitUntil { !self.pageHasFocus }
    }

    var text: String { composer.field.string }
    var hint: String { composer.hint.stringValue }
    var pageHasFocus: Bool { window.firstResponder === test.page.webView }
    var sent: [String] { get async throws { try await test.run("sent") as! [String] } }
    var typed: Int { get async throws { try await test.run("typed") as! Int } }

    func open(_ path: String, _ options: String = "{}") async throws {
        try await test.run("openChat('\(path)', \(options)); 0")
        try await test.waitUntil { self.test.page.openThread?.path == path }
    }

    /// Shows a list with one chat, the one with Alice.
    func showChats(unread: Bool) async throws {
        try await test.show("{ id: 1001, name: 'Alice Example', text: '\(unread ? "New" : "Old")', time: '1m', unread: \(unread) }")
    }

    func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = []) { window.sendEvent(.press(key, modifiers)) }
    func type(_ text: String) { for character in text { press(String(character)) } }

    /// What an input method does with a word that is not finished.
    func compose(_ word: String) {
        let end = NSRange(location: NSNotFound, length: 0)
        composer.field.setMarkedText(word, selectedRange: NSRange(location: word.utf16.count, length: 0), replacementRange: end)
    }

    func confirm(_ word: String) { composer.field.insertText(word, replacementRange: composer.field.markedRange()) }

    func click(_ selector: String) async throws {
        // AppKit does this for every click, but not in a window that is not really in front.
        window.isHandlingEvent = true
        window.makeFirstResponder(test.page.webView)
        window.isHandlingEvent = false
        // An invisible window has to be told to make room for the composer.
        window.layoutIfNeeded()
        let height = Int(test.page.webView.frame.height)
        try await test.waitUntil { await (try? self.test.run("innerHeight")) as? Int == height }
        try await test.click(selector)
    }

    func waitUntilSent(_ messages: [String], file: StaticString = #filePath, line: UInt = #line) async throws {
        try await test.waitUntil(file: file, line: line) { await (try? self.sent)?.count == messages.count }
        let sent = try await sent
        XCTAssertEqual(sent, messages, file: file, line: line)
    }

    func waitForHint(_ part: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        try await test.waitUntil(file: file, line: line) { self.hint.contains(part) }
    }
}

/// Behaves as if the user was working in it, without taking the keyboard from anyone.
private final class TestWindow: MainWindow {
    var isInFront = false {
        didSet {
            let change = isInFront ? NSWindow.didBecomeKeyNotification : NSWindow.didResignKeyNotification
            NotificationCenter.default.post(name: change, object: self)
        }
    }
    var isVisibleToUser = true {
        didSet { NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self) }
    }
    override var isKeyWindow: Bool { isInFront }
    override var isMainWindow: Bool { isInFront }
    override var isInUse: Bool { isInFront && isVisibleToUser }
    /// The frame of this window does not belong in anyone's settings.
    override func setFrameAutosaveName(_ name: NSWindow.FrameAutosaveName) -> Bool { false }
}
