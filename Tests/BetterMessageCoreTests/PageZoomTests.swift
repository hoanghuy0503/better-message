@testable import BetterMessageCore
import XCTest

final class PageZoomTests: XCTestCase {
    func testStepsThroughAllLevelsAndBack() {
        var zoom = PageZoom(0), levels = [zoom.level]
        while let larger = zoom.larger(screenWidth: 5000) { zoom = larger; levels.append(zoom.level) }
        XCTAssertEqual(levels, PageZoom.levels)
        while let smaller = zoom.smaller { zoom = smaller; levels.removeLast() }
        XCTAssertEqual(levels, [zoom.level])
        XCTAssertEqual(zoom.level, 0.5)
    }

    func testThePageNeverGetsTooNarrowForTheChatList() {
        for level in PageZoom.levels {
            let zoom = PageZoom(level)
            XCTAssertGreaterThanOrEqual(zoom.minWindowWidth, 900)
            XCTAssertGreaterThanOrEqual(zoom.minWindowWidth / level, 720, "at \(level)")
        }
        XCTAssertEqual(PageZoom().minWindowWidth, 900)
    }

    func testStopsWhereTheWindowWouldNotFitOnTheScreen() {
        XCTAssertEqual(PageZoom(1.25).larger(screenWidth: 1280)?.level, 1.5)
        XCTAssertNil(PageZoom(1.5).larger(screenWidth: 1200))
    }

    func testRepairsDamagedSettings() {
        for (saved, expected) in [(0.0, 0.5), (1.1, 1.15), (-3, 0.5), (99, 2), (.infinity, 0.5), (.nan, 0.5)] {
            XCTAssertTrue(PageZoom.levels.contains(PageZoom(saved).level), "\(saved)")
            if saved.isFinite { XCTAssertEqual(PageZoom(saved).level, expected, "\(saved)") }
        }
    }
}
