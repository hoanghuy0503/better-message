import AppKit
import BetterMessageCore
@testable import FacebookPage
import XCTest

/// Sending a message through the page's own message box.
@MainActor
final class MessageBoxTests: XCTestCase {
    private let alice = "/messages/t/1001/"
    private let bob = "/messages/t/1002/"

    private func open(_ path: String, _ options: String = "{}") async throws -> TestPage {
        let test = try await TestPage()
        try await open(path, options, in: test)
        return test
    }

    private func open(_ path: String, _ options: String = "{}", in test: TestPage) async throws {
        try await test.run("openChat('\(path)', \(options)); 0")
        try await test.waitUntil { test.page.openThread?.path == path }
    }

    private func send(_ text: String, to path: String, in test: TestPage) async -> SendProblem? {
        var drafts = Drafts()
        drafts.open(ChatThread(path: path))
        drafts.text = text
        drafts.submit()
        return await test.page.send(drafts.nextMessage!)
    }

    private func sent(_ test: TestPage) async throws -> [String] { try await test.run("sent") as! [String] }
    private func typed(_ test: TestPage) async throws -> Int { try await test.run("typed") as! Int }
    private func box(_ test: TestPage) async throws -> String {
        try await test.run("document.querySelector('[role=textbox]').textContent") as! String
    }

    // MARK: Messages that are sent

    func testAMessageIsSentOnceAndLeavesNothingBehind() async throws {
        let test = try await open(alice)
        let problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        try await Task.sleep(for: .milliseconds(400))
        let sent = try await sent(test), box = try await box(test)
        XCTAssertEqual(sent, ["1001: hello"])
        XCTAssertEqual(box, "")
    }

    func testTheTextArrivesTheWayItWasWritten() async throws {
        let test = try await open("/messages/e2ee/t/1001/")
        let texts = [
            "one\ntwo\n\nfour", "Tiếng Việt", "Tie\u{302}\u{301}ng Vie\u{323}\u{302}t", "👨‍👩‍👧 ❤️ 👍🏽", "\"it's\" -- a  test...",
            "<b>1 < 2 && 3</b>", "@Alice hello", "hello @Alice", "مرحبا hello", String(repeating: "long text ", count: 500) + "end",
        ]
        for text in texts {
            let problem = await send(text, to: "/messages/e2ee/t/1001/", in: test)
            XCTAssertNil(problem, text)
        }
        let sent = try await sent(test)
        XCTAssertEqual(sent.map { Array($0.unicodeScalars) }, texts.map { Array("1001: \($0)".unicodeScalars) })
    }

    func testReactMayKeepItsNotesInOnePlace() async throws {
        let test = try await open(alice, "{ hasNotesOnElements: false }")
        var problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        try await open(bob, "{ hasNotesOnElements: false, delay: 5000 }", in: test)
        problem = await send("for Bob", to: bob, in: test)
        XCTAssertEqual(problem, .noMessageBox)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1001: hello"])
    }

    // MARK: Another chat

    func testNothingIsTypedIntoAnotherChat() async throws {
        let test = try await open(bob)
        for path in [alice, "/messages/e2ee/t/1002/"] {
            let problem = await send("hello", to: path, in: test)
            XCTAssertEqual(problem, .chatChanged)
        }
        let sent = try await sent(test), typed = try await typed(test)
        XCTAssertEqual(sent, [])
        XCTAssertEqual(typed, 0)
    }

    func testABoxThatStillBelongsToThePreviousChatIsNotUsed() async throws {
        let test = try await open(alice)
        try await open(bob, "{ delay: 300 }", in: test)
        var problem = await send("for Bob", to: bob, in: test)
        XCTAssertEqual(problem, .noMessageBox)
        let typed = try await typed(test)
        XCTAssertEqual(typed, 0)
        try await test.waitUntil { await (try? test.run("document.querySelector('[role=textbox]').__reactFiber$invented.return.key")) as? String == "1002" }
        problem = await send("for Bob", to: bob, in: test)
        XCTAssertNil(problem)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1002: for Bob"])
    }

    /// Calls the script itself, to have time between the steps.
    private func ask(_ question: String, in test: TestPage) async throws -> String? {
        try await test.page.webView.callAsyncJavaScript(
            "return await window.betterMessage.\(question)", arguments: [:], in: nil, contentWorld: PageScripts.world
        ) as? String
    }

    private func pressEnter(in test: TestPage) {
        test.page.webView.keyDown(with: .press("\r"))
        test.page.webView.keyUp(with: .press("\r", type: .keyUp))
    }

    func testNothingIsSentIfTheChatChangesRightBeforeEnter() async throws {
        for (options, problem) in [("{}", "chatChanged"), ("{ delay: 5000 }", "chatChanged")] {
            let test = try await open(alice)
            let state = try await ask("prepareMessage('hello', '\(alice)')", in: test)
            XCTAssertEqual(state, "ready")
            try await open(bob, options, in: test)
            pressEnter(in: test)
            let result = try await ask("finishMessage()", in: test)
            XCTAssertEqual(result, problem)
            let sent = try await sent(test), box = try await box(test)
            XCTAssertEqual(sent, [])
            XCTAssertEqual(box, "")
        }
    }

    func testAnEnterThatComesTooLateSendsNothing() async throws {
        let test = try await open(alice)
        let state = try await ask("prepareMessage('hello', '\(alice)')", in: test)
        let result = try await ask("finishMessage()", in: test)
        XCTAssertEqual([state, result], ["ready", "refused"])
        // By now the user has written something else in Facebook's box.
        try await test.run("document.execCommand('insertText', false, 'something else'); 0")
        try await Task.sleep(for: .milliseconds(50))
        pressEnter(in: test)
        try await Task.sleep(for: .milliseconds(300))
        var sent = try await sent(test)
        XCTAssertEqual(sent, [])
        // The next one is the user's own.
        pressEnter(in: test)
        try await test.waitUntil { await (try? self.sent(test))?.isEmpty == false }
        sent = try await self.sent(test)
        XCTAssertEqual(sent, ["1001: something else"])
    }

    // MARK: Other problems

    func testFacebooksOwnDraftIsNotTouched() async throws {
        let test = try await open(alice, "{ text: 'written before' }")
        let problem = await send("hello", to: alice, in: test)
        XCTAssertEqual(problem, .occupied)
        let sent = try await sent(test), box = try await box(test)
        XCTAssertEqual(sent, [])
        XCTAssertEqual(box, "written before")
    }

    func testTextFromAnEarlierAttemptIsNotDoubled() async throws {
        let test = try await open(alice, "{ text: 'hello' }")
        let problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1001: hello"])
    }

    func testThereMustBeExactlyOneBox() async throws {
        let test = try await open(alice, "{ hasBox: false }")
        var problem = await send("hello", to: alice, in: test)
        XCTAssertEqual(problem, .noMessageBox)

        try await open(alice, in: test)
        try await test.run("""
            document.body.insertAdjacentHTML('beforeend', '<div id="old" role="textbox" contenteditable="true">An old message</div>'); 0
            """)
        problem = await send("hello", to: alice, in: test)
        XCTAssertEqual(problem, .noMessageBox)

        // A box that nobody can see does not matter.
        try await test.run("document.getElementById('old').style.display = 'none'; 0")
        problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1001: hello"])
    }

    func testARefusedMessageDoesNotStayInTheBox() async throws {
        let test = try await open(alice)
        try await test.run("refusesMessages = true; 0")
        var problem = await send("hello", to: alice, in: test)
        XCTAssertEqual(problem, .refused)
        let box = try await box(test)
        XCTAssertEqual(box, "")

        try await test.run("refusesMessages = false; 0")
        problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1001: hello"])
    }

    func testADialogThatKeepsTheFocusOnlyDelaysTheMessage() async throws {
        let test = try await open(alice)
        try await test.run("""
            document.body.insertAdjacentHTML('beforeend', '<div id="dialog" role="dialog"><button>OK</button></div>');
            const button = document.querySelector('#dialog button');
            const keepFocus = (event) => { if (event.target !== button) button.focus(); };
            document.addEventListener('focusin', keepFocus);
            button.focus();
            """)
        var problem = await send("hello", to: alice, in: test)
        XCTAssertEqual(problem, .refused)
        try await test.run("document.removeEventListener('focusin', keepFocus); document.getElementById('dialog').remove(); 0")
        problem = await send("hello", to: alice, in: test)
        XCTAssertNil(problem)
        let sent = try await sent(test)
        XCTAssertEqual(sent, ["1001: hello"])
    }

    func testAnInterruptedMessageMayHaveBeenSent() async throws {
        let test = try await open(alice)
        try await test.run("refusesMessages = true; 0")
        let sending = Task { await send("hello", to: alice, in: test) }
        try await test.waitUntil { await (try? self.box(test)) == "hello" }
        try await Task.sleep(for: .milliseconds(100))
        try await test.load(address: "https://www.facebook.com\(alice)")
        let problem = await sending.value
        XCTAssertEqual(problem, .unknown)
    }
}

extension NSEvent {
    /// A key press without a keyboard.
    static func press(_ characters: String, _ modifiers: ModifierFlags = [], type: EventType = .keyDown) -> NSEvent {
        let codes: [String: UInt16] = ["\r": 36, "\t": 48, " ": 49, "\u{7f}": 51]
        return keyEvent(
            with: type, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: codes[characters] ?? 0
        )!
    }
}
