import BetterMessageCore
@testable import FacebookPage
import WebKit
import XCTest

/// Choosing files to send, and saving files from chats.
@MainActor
final class FileTests: XCTestCase {
    private let messages = "https://www.facebook.com/messages/t/1001/"
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "BetterMessageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try FileManager.default.removeItem(at: folder) }

    /// Puts something into the conversation, clicks it with the mouse, and collects what is reported.
    private func click(_ element: String, in test: TestPage) async throws -> [String] {
        var events: [String] = []
        test.page.onDownload = {
            switch $0 {
            case .started(let name): events.append("started \(name)")
            case .saved(let file): events.append("saved \(file.lastPathComponent)")
            case .failed(let name, _): events.append("failed \(name)")
            }
        }
        try await test.run("document.getElementById('conversation').innerHTML = `\(element)`; 0")
        try await test.click("#conversation > *")
        try await test.waitUntil { events.count >= 2 }
        return events
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
    }

    // MARK: Sending

    func testThePageGetsTheChosenFiles() async throws {
        let file = folder.appending(path: "Invented photo.png")
        try Data("not really a photo".utf8).write(to: file)
        let test = try await TestPage(address: messages)
        var asked: [Bool] = []
        test.page.onChooseFiles = { several, folders in asked.append(contentsOf: [several, folders]); return [file] }

        try await test.run("""
            document.getElementById('conversation').innerHTML = '<input type="file" multiple>';
            document.querySelector('input').onchange = async ({ target }) => {
              window.received = target.files[0].name + ': ' + await target.files[0].text();
            }; 0
            """)
        try await test.click("#conversation > *")
        try await test.waitUntil { await (try? test.run("window.received")) as? String != nil }
        let received = try await test.run("window.received") as? String
        XCTAssertEqual(received, "Invented photo.png: not really a photo")
        XCTAssertEqual(asked, [true, false], "several files, but no folders")
    }

    // MARK: Saving

    func testFilesFromEncryptedChatsAreSaved() async throws {
        let test = try await TestPage(address: messages, downloadsFolder: folder)
        try await test.run("window.file = URL.createObjectURL(new Blob(['An invented report'], { type: 'application/pdf' })); 0")
        for expected in ["Report.pdf", "Report 2.pdf"] {
            let events = try await click("<a target='_blank' download='Report.pdf' href='${file}'>Report.pdf</a>", in: test)
            XCTAssertEqual(events, ["started Report.pdf", "saved \(expected)"])
        }
        XCTAssertEqual(try files(), ["Report 2.pdf", "Report.pdf"])
        let saved = folder.appending(path: "Report.pdf")
        XCTAssertEqual(try String(contentsOf: saved, encoding: .utf8), "An invented report")
        let quarantine = try saved.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties
        XCTAssertEqual(quarantine?[kLSQuarantineTypeKey as String] as? String, kLSQuarantineTypeWebDownload as String)
        XCTAssertNil(quarantine?[kLSQuarantineDataURLKey as String], "no trace of where it came from")
        XCTAssertEqual(test.browser + test.loads, [])
    }

    func testFilesFromOtherChatsAreSavedInsteadOfOpened() async throws {
        let test = try await TestPage(address: messages)
        for (href, isSaved) in [
            ("https://cdn.fbsbx.com/v/t59/Invented%20report.pdf?x=1&dl=1", true),
            ("https://scontent-xyz.fbcdn.net/v/photo.jpg?dl=1", true),
            ("https://www.facebook.com/messages/file", true),
            // Anyone's server could be behind these.
            ("https://example.com/setup.dmg", false),
            ("https://fbcdn.net.evil.com/photo.jpg", false),
        ] {
            test.downloads = []
            test.browser = []
            try await test.run("document.getElementById('conversation').innerHTML = `<a download target='_blank' href='\(href)'>File</a>`; 0")
            try await test.click("#conversation > *")
            try await test.waitUntil { !(test.downloads + test.browser).isEmpty }
            XCTAssertEqual(test.downloads, isSaved ? [href] : [])
            XCTAssertEqual(test.browser, isSaved ? [] : [href])
        }
        XCTAssertEqual(test.loads, [])
        XCTAssertEqual(test.page.openThread?.id, "1001", "the chat stays open")
    }

    func testDownloadImageInTheContextMenu() async throws {
        let test = try await TestPage(address: messages, downloadsFolder: folder)
        let menu = NSMenu()
        for name in ["CopyImage", "DownloadImage", "OpenImageInNewWindow", "DownloadLinkedFile"] {
            let item = NSMenuItem(title: name, action: #selector(NSText.copy(_:)), keyEquivalent: "")
            item.identifier = NSUserInterfaceItemIdentifier("WKMenuItemIdentifier" + name)
            menu.addItem(item)
        }
        test.page.webView.willOpenMenu(menu, with: NSEvent())
        XCTAssertEqual(menu.items.map(\.title), ["CopyImage", "DownloadImage"], "the others would do nothing")

        for (source, isInPage) in [("https://scontent.fbcdn.net/v/photo.jpg?x=1", false), ("' + await inPage() + '", true)] {
            test.downloads = []
            var saved: [String] = []
            test.page.onDownload = { if case .saved(let file) = $0 { saved.append(file.lastPathComponent) } }
            _ = try await test.page.webView.callAsyncJavaScript("""
                const inPage = async () => {
                  const canvas = document.createElement('canvas');
                  return URL.createObjectURL(await new Promise((done) => canvas.toBlob(done, 'image/jpeg')));
                };
                const image = document.createElement('img');
                document.getElementById('conversation').replaceChildren(image);
                image.src = '\(source)';
                await new Promise((done) => { image.onload = image.onerror = done; });
                image.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true }));
                """, contentWorld: .page)
            menu.performActionForItem(at: 1)
            try await test.waitUntil { !(test.downloads + saved).isEmpty }
            XCTAssertEqual(test.downloads, isInPage ? [] : [source])
            XCTAssertEqual(saved, isInPage ? ["photo.jpg"] : [])
        }
    }

    func testAnswersThatAreFilesAreSaved() {
        for (address, disposition, canShow, expected) in [
            ("https://www.facebook.com/messages/", nil, true, WKNavigationResponsePolicy.allow),
            ("https://www.facebook.com/messages/", "inline", true, .allow),
            ("https://www.facebook.com/x", "Attachment; filename=x.html", true, .download),
            ("https://cdn.fbsbx.com/x.zip", nil, false, .download),
            // Only a frame inside the page can show another server.
            ("https://example.com/", nil, true, .allow),
            ("https://example.com/x.zip", "attachment", false, .cancel),
        ] {
            let headers = disposition.map { ["Content-Disposition": $0] }
            let response = HTTPURLResponse(url: URL(string: address)!, statusCode: 200, httpVersion: nil, headerFields: headers)!
            XCTAssertEqual(ChatPage.policy(for: response, canShow: canShow), expected, "\(address) \(disposition ?? "")")
        }
    }

    func testAFileCannotChooseItsFolder() async throws {
        let test = try await TestPage(address: messages, downloadsFolder: folder)
        try await test.run("window.file = URL.createObjectURL(new Blob(['x'])); 0")
        _ = try await click("<a download='../../.outside.txt' href='${file}'>File</a>", in: test)
        let names = try files()
        XCTAssertEqual(names.count, 1)
        XCTAssertFalse(names.contains { $0.hasPrefix(".") }, "\(names)")
    }
}
