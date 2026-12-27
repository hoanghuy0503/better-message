import BetterMessageCore
import XCTest

final class FileNameTests: XCTestCase {
    private func name(_ suggestion: String, taken: Set<String> = []) -> String {
        FileName.available(for: FileName.clean(suggestion), isTaken: taken.contains)
    }

    func testKeepsOrdinaryNames() {
        for ordinary in ["photo.jpg", "Báo cáo quý 3.pdf", "👍.png", "archive.tar.gz", "README"] {
            XCTAssertEqual(name(ordinary), ordinary)
        }
    }

    func testNeverReplacesAnotherFile() {
        XCTAssertEqual(name("photo.jpg", taken: ["photo.jpg"]), "photo 2.jpg")
        XCTAssertEqual(name("photo.jpg", taken: ["photo.jpg", "photo 2.jpg"]), "photo 3.jpg")
        XCTAssertEqual(name("README", taken: ["README"]), "README 2")
    }

    func testCannotLeaveTheFolderHideOrDisguiseItself() {
        XCTAssertEqual(name("../../Library/x.plist"), "-..-Library-x.plist")
        XCTAssertEqual(name(".zshrc"), "zshrc")
        XCTAssertEqual(name("invoice\u{202E}fdp.app"), "invoicefdp.app")
        XCTAssertEqual(name("two\nlines.txt"), "two lines.txt")
        for empty in ["", " ", "..", "\u{0}"] { XCTAssertEqual(name(empty), "download") }
    }

    func testShortensLongNamesButKeepsTheEnding() {
        let long = name(String(repeating: "ệ", count: 400) + ".pdf")
        XCTAssertLessThanOrEqual(long.utf8.count, 200)
        XCTAssertTrue(long.hasSuffix("ệ.pdf"))
        XCTAssertEqual(name("a." + String(repeating: "b", count: 400)), "download")
    }
}
