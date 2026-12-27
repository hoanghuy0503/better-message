@testable import FacebookPage
import WebKit
import XCTest

/// What happens when the page crashes or cannot be loaded.
@MainActor
final class RecoveryTests: XCTestCase {
    private let chat = "https://www.facebook.com/messages/t/1001/"
    private var problems: [String] = []

    private func makePage() async throws -> TestPage {
        let test = try await TestPage(address: chat)
        problems = []
        test.page.onProblem = { [unowned self] in
            switch $0 {
            case .unreachable: problems.append("unreachable")
            case .crashing: problems.append("crashing")
            case .notReloaded: problems.append("not reloaded")
            case nil: problems.append("solved")
            }
        }
        return test
    }

    private func fail(_ test: TestPage, _ domain: String, _ code: Int) {
        let error = NSError(domain: domain, code: code)
        test.page.webView(test.page.webView, didFailProvisionalNavigation: nil, withError: error)
    }

    func testAPageThatCrashedIsLoadedAgainWithTheSameChat() async throws {
        let test = try await makePage()
        let process = try XCTUnwrap(test.page.webView.value(forKey: "_webProcessIdentifier") as? pid_t)
        XCTAssertGreaterThan(process, 0)
        kill(process, SIGKILL)
        try await test.waitUntil { !test.loads.isEmpty }
        XCTAssertEqual(test.loads, [chat])
        XCTAssertEqual(problems, [])
    }

    func testAPageThatKeepsCrashingIsLeftAloneUntilTheUserTriesAgain() async throws {
        let test = try await makePage()
        for loads in [1, 2, 3, 3, 3] {
            test.page.webViewWebContentProcessDidTerminate(test.page.webView)
            try await test.waitUntil { test.loads.count >= loads }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(test.loads, [chat, chat, chat])
        XCTAssertEqual(problems, ["crashing", "crashing"])
        test.page.reload()
        try await test.waitUntil { test.loads.count == 4 }
    }

    func testAFailedReloadKeepsThePageThatIsStillThere() async throws {
        let test = try await makePage()
        fail(test, NSURLErrorDomain, NSURLErrorNotConnectedToInternet)
        XCTAssertEqual(problems, ["not reloaded"])
        XCTAssertNil(test.page.connection)
    }

    func testKeepsTryingWhileThereIsNoPage() async throws {
        let test = try await makePage()
        test.page.webView(test.page.webView, didFail: nil, withError: URLError(.networkConnectionLost))
        XCTAssertEqual(problems, ["unreachable"])
        XCTAssertNotNil(test.page.connection)

        test.page.webView(test.page.webView, didCommit: nil)
        XCTAssertEqual(problems, ["unreachable", "solved"])
        XCTAssertNil(test.page.connection)
    }

    func testInterruptedLoadsAreNotAProblem() async throws {
        let test = try await makePage()
        fail(test, NSURLErrorDomain, NSURLErrorCancelled)
        fail(test, "WebKitErrorDomain", 102)
        XCTAssertEqual(problems, [])
    }
}
