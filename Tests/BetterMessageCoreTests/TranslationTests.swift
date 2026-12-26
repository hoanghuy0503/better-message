import Foundation
import XCTest

/// Every text in the app must have a Vietnamese translation, and no translation may be left over.
final class TranslationTests: XCTestCase {
    func testVietnameseIsComplete() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardized
        let sources = try FileManager.default
            .contentsOfDirectory(at: root.appending(path: "Sources/BetterMessage"), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined()
        let used = Set(sources.matches(of: /\b(?:localized|item|menu)\("([^"]+)"/).map { String($0.1) })
        XCTAssertGreaterThan(used.count, 20)

        let file = root.appending(path: "App/vi.lproj/Localizable.strings")
        let translations = try XCTUnwrap(NSDictionary(contentsOf: file) as? [String: String])
        // The app's name is the same in every language.
        XCTAssertEqual(used.subtracting(["Better Message"]).symmetricDifference(translations.keys), [])
        XCTAssertFalse(translations.values.contains(""))
    }
}
