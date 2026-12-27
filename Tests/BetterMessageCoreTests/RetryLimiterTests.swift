@testable import BetterMessageCore
import XCTest

final class RetryLimiterTests: XCTestCase {
    func testStopsALoopAndRecovers() {
        var limiter = RetryLimiter()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertEqual((0..<6).map { limiter.allowsAttempt(now: start + Double($0)) }, [true, true, true, false, false, false])
        XCTAssertFalse(limiter.allowsAttempt(now: start + 59))
        // Refused attempts do not count, so a loop that has ended is forgotten.
        XCTAssertTrue(limiter.allowsAttempt(now: start + 60))
    }

    func testOccasionalRedirectsAreNeverStopped() {
        var limiter = RetryLimiter()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertTrue((0..<50).allSatisfy { limiter.allowsAttempt(now: start + Double($0) * 25) })
    }
}
