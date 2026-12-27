import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

@MainActor
final class InjectedScriptTests: XCTestCase {
    private let alice = "{ id: 1001, name: 'Alice Example', text: 'See you at 7', time: '5m', unread: true }"
    private let bob = "{ id: 1002, name: 'Bob Sample', text: 'You: thanks', time: '2h' }"

    // MARK: Reading the chat list

    func testReadsTheEnglishList() async throws {
        let test = try await TestPage()
        try await test.show("\(alice), \(bob), { id: 1003, name: 'Weekend Trip', text: 'Dan: ok', time: '3w', encrypted: true, unread: true }")

        XCTAssertEqual(test.rows.map(\.thread.path), ["/messages/t/1001/", "/messages/t/1002/", "/messages/e2ee/t/1003/"])
        XCTAssertEqual(test.rows.map(\.isUnread), [true, false, true])
        XCTAssertEqual(test.rows.map(\.isOwnMessage), [false, true, false])
        XCTAssertEqual(test.rows.map(\.ageInMinutes), [5, 120, 30240])
        XCTAssertEqual(test.rows[0].name, "Alice Example")
        XCTAssertEqual(test.rows[0].preview, "See you at 7")
        XCTAssertEqual(test.rows[2].preview, "Dan: ok")
    }

    func testReadsTheVietnameseList() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Nguyễn Văn Mẫu', text: 'Tối nay đi ăn không?', time: 'Vừa xong', unread: true },
            { id: 1002, name: 'Trần Thị Ví Dụ', text: 'Bạn: cảm ơn nhé', time: '10 phút' },
            { id: 1003, name: 'Nhóm Thử Nghiệm', text: 'Bạn bè ơi', time: '2 giờ', unread: true },
            { id: 1004, name: 'Lê Minh Họa', text: 'ok', time: '3 ngày' }
            """)
        XCTAssertEqual(test.rows.map(\.name), ["Nguyễn Văn Mẫu", "", "Nhóm Thử Nghiệm", ""])
        XCTAssertEqual(test.rows[0].preview, "Tối nay đi ăn không?")
        XCTAssertEqual(test.rows.map(\.isOwnMessage), [false, true, false, false])
        XCTAssertEqual(test.rows.map(\.ageInMinutes), [0, 10, 120, 4320])
    }

    func testTextOfReadChatsStaysInThePage() async throws {
        let test = try await TestPage()
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'private words', time: '1h' }")
        XCTAssertEqual(test.rows.count, 1)
        XCTAssertEqual(test.rows[0].name + test.rows[0].preview, "")
        XCTAssertFalse(test.rows[0].textKey.contains("private"))
    }

    func testKeyFollowsTheTextOnly() async throws {
        let test = try await TestPage()
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'one', time: '1m' }")
        let first = test.rows[0].textKey
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'one', time: '2m', unread: true }")
        XCTAssertEqual(test.rows[0].textKey, first)
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'two', time: '2m', unread: true }")
        XCTAssertNotEqual(test.rows[0].textKey, first)
    }

    func testOpenChatIncludesItsTextWhileThePageHasNoFocus() async throws {
        let test = try await TestPage(address: "https://www.facebook.com/messages/t/1001")
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'new', time: '1m' }, { id: 1002, name: 'Bob Sample', text: 'x' }")
        XCTAssertEqual(test.rows.map(\.name), ["Alice Example", ""])
        XCTAssertEqual(test.page.openThread?.id, "1001")
    }

    func testReadsEmojiAndSkipsScreenReaderHints() async throws {
        let test = try await TestPage()
        try await test.show("{ id: 1001, name: 'Alice Example', text: `Great ${emoji('🎉')} news`, time: '1m', unread: true, hint: 'Unread message:' }")
        XCTAssertEqual(test.rows.map(\.name), ["Alice Example"])
        XCTAssertEqual(test.rows.map(\.preview), ["Great 🎉 news"])
    }

    func testAMessageThatIsOnlyAnEmojiCountsAsUnread() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: emoji('👍'), unread: true },
            { id: 1002, name: 'Bob Sample', text: emoji('😂') + ' ' + emoji('😂'), unread: true },
            { id: 1003, name: 'Carol Demo', text: '<span class="emoji">🫠</span>', unread: true },
            { id: 1004, name: 'Dan Demo', text: emoji('👍') }
            """)
        XCTAssertEqual(test.rows.map(\.isUnread), [true, true, true, false])
        XCTAssertEqual(test.rows.map(\.preview), ["👍", "😂 😂", "🫠", ""])
    }

    func testNoticesWhenOneEmojiReplacesAnother() async throws {
        let test = try await TestPage()
        try await test.show("{ id: 1001, name: 'Alice Example', text: emoji('👍'), unread: true }")
        let first = test.rows[0].textKey
        // The page keeps the image and only changes what it shows.
        try await test.run("document.querySelector('.emoji img').alt = '❤️'; 0")
        try await test.waitUntil { test.rows[0].textKey != first }
    }

    func testUnknownTimeLabelsAreIgnoredAndSpokenOnesUnderstood() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: '5m', time: 'sometime', unread: true },
            { id: 1002, name: 'Bob Sample', text: 'hey', time: '•', timeLabel: '7 minutes ago', unread: true }
            """)
        XCTAssertEqual(test.rows.map(\.ageInMinutes), [nil, 7])
        XCTAssertEqual(test.rows.map(\.preview), ["5m", "hey"])
    }

    func testReadsWhenEachMessageWasSent() async throws {
        let test = try await TestPage()
        // A link that is not a chat must not mix up the others.
        try await test.run("document.getElementById('list').insertAdjacentHTML('beforebegin', '<a href=\"/help/t/1/\">Help</a>'); 0")
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: 'hi', time: '1m', sentAt: 1766900000123 },
            { id: 1002, name: 'Bob Sample', text: 'yo', time: '2h' },
            { id: 1003, name: 'Weekend Trip', text: 'plan', time: '3h', encrypted: true, sentAt: 1766890000456 }
            """)
        XCTAssertEqual(test.rows.map { $0.sentAt?.timeIntervalSince1970 }, [1_766_900_000.123, nil, 1_766_890_000.456])
    }

    func testNoticesWhenTheSameMessageIsSentAgain() async throws {
        let test = try await TestPage()
        try await test.show("{ id: 1001, name: 'Alice Example', text: 'ok', time: 'now', unread: true, sentAt: 1766900000000 }")
        var expected = test.rows
        try await test.run("sendAgain(1001, 1766900005000); 0")
        try await test.waitUntil { test.rows != expected }
        expected[0].sentAt? += 5
        XCTAssertEqual(test.rows, expected)
        let reports = test.reports
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertEqual(test.reports, reports, "nothing has changed since")
    }

    /// The exact times are an extra. Facebook must not notice either if they cannot be read any more.
    func testDoesWithoutExactTimesIfThePageKeepsThemDifferently() async throws {
        for change in ["delete page.__reactContainer$invented", "page.__reactContainer$invented = { get stateNode() { throw new Error('changed'); } }"] {
            let test = try await TestPage()
            try await test.run("""
                const page = document.body.firstElementChild, errors = [];
                window.addEventListener('error', (event) => errors.push(event.message));
                \(change); 0
                """)
            try await test.show("{ id: 1001, name: 'Alice Example', text: 'ok', time: 'now', unread: true, sentAt: 1766900000000 }")
            XCTAssertEqual(test.rows.map(\.preview), ["ok"])
            XCTAssertEqual(test.rows.map(\.sentAt), [nil])
            let errors = try await test.run("errors") as? [String]
            XCTAssertEqual(errors, [])
        }
    }

    func testTimeLabelWithoutItsOwnElementIsNotPartOfTheMessage() async throws {
        let test = try await TestPage()
        try await test.run("show([\(alice)]); document.querySelector('abbr').replaceWith('5 phút'); 0")
        try await test.waitUntil { !test.rows.isEmpty }
        XCTAssertEqual(test.rows.map(\.preview), ["See you at 7"])
        XCTAssertEqual(test.rows.map(\.ageInMinutes), [5])
    }

    func testIgnoresLinksThatAreNotChatRows() async throws {
        let test = try await TestPage()
        try await test.run("""
            document.getElementById('conversation').innerHTML = `
              <a target="_blank" href="/messages/t/9001/"><b>Look</b> <b>here</b></a>
              <a href="https://example.com/messages/t/9002/"><b>Look</b> <b>here</b></a>
              <a href="/groups/t/9003/"><b>Look</b> <b>here</b></a>
              <a href="/messages/t/9004/"><b>Only a name</b></a>`; 0
            """)
        try await test.show(alice)
        XCTAssertEqual(test.rows.map(\.thread.id), ["1001"])
    }

    func testLabelledMutedChatsAreRecognised() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: 'a', badge: 'Muted' },
            { id: 1002, name: 'Bob Sample', text: 'b', badge: 'Đã tắt thông báo' },
            { id: 1003, name: 'Carol Demo', text: 'c', badge: 'Active now' }
            """)
        XCTAssertEqual(test.rows.map(\.isMuted), [true, true, false])
    }

    func testOwnPhotosAndMixedWritingDirectionsAreRecognisedAsOwn() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: 'You sent a photo.' },
            { id: 1002, name: 'Trần Thị Ví Dụ', text: 'Bạn đã gửi một ảnh.' },
            { id: 1003, name: 'Bob Sample', text: '\\u200e\\u2068You\\u2069: \\u2068שלום\\u2069' },
            { id: 1004, name: 'Carol Demo', text: 'You are late', unread: true },
            { id: 1005, name: 'Lê Văn Mẫu', text: 'Bạn ơi', unread: true },
            { id: 1006, name: 'Dan Demo', text: 'Your turn' }
            """)
        XCTAssertEqual(test.rows.map(\.isOwnMessage), [true, true, true, false, false, false])
    }

    /// Seen on the real page: "Missed call" until the chat is read, then a sentence that starts with "You".
    func testAMissedCallIsNewsOnlyWhileItIsUnread() async throws {
        let test = try await TestPage(address: "https://www.facebook.com/messages/e2ee/t/1001")
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: 'Missed call', time: '1m', unread: true, encrypted: true, hint: 'Unread message:' }
            """)
        XCTAssertEqual(test.rows.map(\.preview), ["Missed call"])
        XCTAssertEqual(test.rows.map(\.isOwnMessage), [false])

        try await test.show("{ id: 1001, name: 'Alice Example', text: 'You missed an audio call from Alice.', time: '1m', encrypted: true }")
        XCTAssertEqual(test.rows.map(\.isOwnMessage), [true])
    }

    func testMutedChatsAreRecognisedByTheirIconInAnyLanguage() async throws {
        let test = try await TestPage()
        let bell = "M2.5 6c0-.322.028-.637.081-.943l8.296 8.296z"
        try await test.show("""
            { id: 1001, name: 'Alice Example', text: 'a', icon: { shape: '\(bell)', label: 'ミュート中' } },
            { id: 1002, name: 'Bob Sample', text: 'b', icon: { shape: '\(bell)' } },
            { id: 1003, name: 'Carol Demo', text: 'c', icon: { shape: 'M10 8.25a1.75 1.75 0 1 0 0 3.5z', label: 'Pinned' } }
            """)
        XCTAssertEqual(test.rows.map(\.isMuted), [true, true, false])
    }

    func testTypingIndicatorIsNotAMessage() async throws {
        let test = try await TestPage()
        try await test.show("\(alice), { id: 1002, name: 'Bob Sample', text: 'Bob is typing…', unread: true }")
        XCTAssertEqual(test.rows.map(\.thread.id), ["1001"])
    }

    // MARK: The report people share

    func testStructureReportContainsNoNamesOrMessages() async throws {
        let test = try await TestPage()
        try await test.show("""
            { id: 1001, name: 'Alice Example 🌵', text: 'secret 1234 👩‍👩‍👧❤️ €', time: '5m', unread: true, badge: 'Muted' },
            { id: 1002, name: 'Nguyễn Văn Mẫu', text: 'Bạn: bí mật <img alt="🎂">', time: '2 giờ' },
            { id: 1003, name: 'Bob Sample', text: 'call this phone', time: '2h' }
            """)
        try await test.run("openChat('/messages/t/1003/', { text: 'my draft' }); 0")
        try await showCallDialog(
            "Couldn't call Carol Demo",
            install: "<a href='https://l.facebook.com/l.php?u=https%3A%2F%2Fwww.google.com%2Fchrome%2F'>Install Chrome</a>", in: test)
        let file = URL(filePath: #filePath).appending(path: "../../../Tools/describe-page.js").standardized
        let report = try await test.run(String(contentsOf: file, encoding: .utf8)) as? String ?? ""
        for word in ["Alice", "Example", "secret", "1234", "Nguyễn", "Mẫu", "mật", "1001", "1002", "phone", "draft", "Carol", "Demo"] {
            XCTAssertFalse(report.contains(word), word)
        }
        XCTAssertFalse(report.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0 == "❤" || $0 == "€" })
        for detail in [
            "chat links: 3", "Couldn't call □ □", "Not Now", "Install Chrome", "to=google",
            "top bar: hidden, room for it: 0px", "message boxes: 1", "page: 1200x800, conversation: from 0 to 800",
            "aria-label=\"Muted\"", "text \"□ # ◇ ◇\" weight=600", "text \"Bạn: □ □\" weight=400", "alt=\"◇\"",
        ] {
            XCTAssertTrue(report.contains(detail), "\(detail) missing from:\n\(report)")
        }
    }

    // MARK: Trust

    func testOtherSitesCannotReachTheApp() async throws {
        let post = "window.webkit.messageHandlers.betterMessage.postMessage({ kind: 'notification', id: 1, title: 'x' }); 0"
        for (address, isAccepted) in [
            ("https://www.facebook.com/messages/", true), // Shows that the attempt below would work.
            ("https://facebook.com.evil.com/messages/", false),
            ("https://evilfacebook.com/messages/", false),
            ("http://www.facebook.com/messages/", false),
        ] {
            let test = try await TestPage(address: address)
            try await test.run("show([\(alice)]); 0")
            try await test.run(post, in: PageScripts.world)
            if isAccepted { try await test.waitUntil { !test.notifications.isEmpty && !test.rows.isEmpty } }
            try await Task.sleep(for: .milliseconds(600))
            XCTAssertEqual(test.notifications.count, isAccepted ? 1 : 0, address)
            XCTAssertEqual(test.rows.count, isAccepted ? 1 : 0, address)
        }
    }

    func testThePageCannotSeeTheBridge() async throws {
        let test = try await TestPage()
        let visible = try await test.run("[typeof window.betterMessage, typeof window.webkit?.messageHandlers?.betterMessage].join()")
        XCTAssertEqual(visible as? String, "undefined,undefined")
    }

    func testTheListReturnsToItsTopWhereNewMessagesAppear() async throws {
        let test = try await TestPage()
        try await test.show((1...40).map { "{ id: \(2000 + $0), name: 'Person \($0)', text: 'hi' }" }.joined(separator: ","))
        XCTAssertEqual(test.isAtTop, true)

        // Like Facebook, remove the rows far above the visible part and leave empty space for them.
        try await test.run("""
            const far = [...document.querySelectorAll('[role=row]')].slice(0, 11);
            const spaces = far.map(() => Object.assign(document.createElement('div'), { style: 'height: 72px' }));
            document.getElementById('side').scrollTop = 1800;
            far.forEach((row, index) => row.replaceWith(spaces[index])); 0
            """)
        try await test.waitUntil { test.rows.count == 29 }
        XCTAssertEqual(test.isAtTop, false)

        test.page.showNewestChats()
        try await test.waitUntil { (try? await test.run("document.getElementById('side').scrollTop")) as? Int == 0 }
        try await test.run("document.querySelector('[role=row]').className = 'unread'; 0")
        try await test.waitUntil { test.rows.first?.isUnread == true }
        XCTAssertEqual(test.isAtTop, false, "back at the top, but the first rows are still missing")
        try await test.run("spaces.forEach((space, index) => space.replaceWith(far[index])); 0")
        try await test.waitUntil { test.rows.count == 40 }
        XCTAssertEqual(test.isAtTop, true)
    }

    func testOnlyTheMainChatListIsReported() async throws {
        for (path, isReported) in [
            ("/messages", true), ("/messages/new/", true), ("/messages/t/1001/", true), ("/messages/e2ee/t/1001", true),
            ("/messages/requests/", false), ("/messages/archived/t/1001/", false), ("/messages/e2ee/requests/t/1001/", false),
            ("/messenger_media/", false), ("/alice.example", false),
        ] {
            let test = try await TestPage(address: "https://www.facebook.com" + path)
            try await test.run("show([\(alice)]); 0")
            if isReported { try await test.waitUntil { test.reports > 0 } } else { try await Task.sleep(for: .milliseconds(400)) }
            XCTAssertEqual(test.reports > 0, isReported, path)
        }
    }

    // MARK: window.Notification

    func testPageNotificationsReachTheApp() async throws {
        let test = try await TestPage()
        let state = try await test.run("[typeof Notification, Notification.permission, Notification.name].join()")
        XCTAssertEqual(state as? String, "function,granted,Notification")

        try await test.run("""
            new Notification('Alice Example', { body: 'hello', data: { url: 'https:\\\\/\\\\/www.facebook.com\\\\/messages\\\\/t\\\\/1001' } });
            new Notification('Bob Sample', { tag: 'x' });
            new Notification('Carol Demo'); 0
            """)
        try await test.waitUntil { test.notifications.count == 3 }
        XCTAssertEqual(test.notifications.map(\.title), ["Alice Example", "Bob Sample", "Carol Demo"])
        XCTAssertEqual(test.notifications.map(\.body), ["hello", "", ""])
        XCTAssertEqual(test.notifications.map(\.thread?.id), ["1001", nil, nil])
    }

    // MARK: Calls

    /// Facebook's dialog after an attempt to call. Whether its buttons are links is not known.
    private func showCallDialog(_ text: String, install: String, in test: TestPage) async throws {
        try await test.run("""
            document.body.insertAdjacentHTML('beforeend', `<div role="dialog" id="call" style="position: fixed; top: 0">
              <h2>\(text)</h2> <div role="button" tabindex="0">Not Now</div> \(install)</div>`); 0
            """)
    }

    func testEachRefusedCallIsReportedOnce() async throws {
        let test = try await TestPage()
        var calls = 0
        test.page.onRefusedCall = { calls += 1 }
        try await showCallDialog(
            "Get Chrome to make calls", install: "<div role='button' tabindex='0'><span>Install Chrome</span></div>", in: test)
        try await test.waitUntil { calls == 1 }
        // Facebook keeps changing the page while the dialog is open.
        try await test.show("\(alice), \(bob)")
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(calls, 1)

        try await test.run("document.getElementById('call').remove(); 0")
        // The script looks for the dialog whenever it reports the chats.
        try await test.show(alice)
        try await showCallDialog(
            "Tải Chrome để gọi", install: "<a target='_blank' href='https://www.google.com/chrome/'>Cài đặt Chrome</a>", in: test)
        try await test.waitUntil { calls == 2 }
    }

    func testChromeInAMessageOrInOtherDialogsIsNotACall() async throws {
        let test = try await TestPage()
        test.page.onRefusedCall = { XCTFail("not a call") }
        try await showCallDialog("My old Chrome bumper", install: "<div role='button'>Chromebook</div>", in: test)
        try await test.run("""
            document.getElementById('conversation').innerHTML = '<a href="https://www.google.com/chrome/">Try Chrome</a>'; 0
            """)
        try await Task.sleep(for: .milliseconds(500))
    }

    // MARK: The worker for encrypted chats

    /// WebKit gives a shared worker its own process and ends that whenever memory is tight.
    func testThePageRunsItsWorkerInItsOwnProcess() async throws {
        let test = try await TestPage()
        // Chooses the way Facebook does.
        let worker = try await test.page.webView.callAsyncJavaScript("""
            const isShared = 'SharedWorker' in window && typeof window.SharedWorker === 'function';
            const script = 'data:text/javascript,' + encodeURIComponent(`
                const kind = self.constructor.name;
                self.onconnect = (event) => event.ports[0].postMessage(kind);
                self.postMessage?.(kind);
            `);
            const worker = isShared ? new SharedWorker(script).port : new Worker(script);
            return await new Promise((resolve) => { worker.onmessage = (event) => resolve(event.data); });
            """, contentWorld: .page)
        XCTAssertEqual(worker as? String, "DedicatedWorkerGlobalScope")
    }

    // MARK: Opening a chat

    func testOpeningAChatClicksItsRow() async throws {
        let test = try await TestPage()
        try await test.show("\(alice), \(bob)")
        await test.page.open(ChatThread(path: "/messages/t/1002/")!)
        XCTAssertEqual(test.page.openThread?.id, "1002")
        let clicks = try await test.run("window.clicks")
        XCTAssertEqual(clicks as? Int, 1, "the page was not reloaded")
    }
}
