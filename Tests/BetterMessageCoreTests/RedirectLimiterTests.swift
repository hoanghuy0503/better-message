@testable import BetterMessageCore
import XCTest

final class RedirectLimiterTests: XCTestCase {
    func testStopsALoopAndRecovers() {
        var limiter = RedirectLimiter()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertEqual((0..<6).map { limiter.allowsRedirect(now: start + Double($0)) }, [true, true, true, false, false, false])
        XCTAssertFalse(limiter.allowsRedirect(now: start + 59))
        // Refused attempts do not count, so a loop that has ended is forgotten.
        XCTAssertTrue(limiter.allowsRedirect(now: start + 60))
    }

    func testOccasionalRedirectsAreNeverStopped() {
        var limiter = RedirectLimiter()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertTrue((0..<50).allSatisfy { limiter.allowsRedirect(now: start + Double($0) * 25) })
    }
}
