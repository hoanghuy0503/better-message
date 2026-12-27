import AppKit
import WebKit

/// A web view whose context menu only offers what works in this app, and whose key presses can go elsewhere.
final class PageView: WKWebView {
    var onSaveImage: () -> Void = {}
    /// Returning true keeps a key press from the page.
    var onKeyDown: (NSEvent) -> Bool = { _ in false }

    override func keyDown(with event: NSEvent) {
        if !onKeyDown(event) { super.keyDown(with: event) }
    }

    /// The page gets commands such as Cmd+V before the menu does. What is kept from the page goes on to the menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let isForPage = event.modifierFlags.contains(.command) && window?.firstResponder === self
        return isForPage && onKeyDown(event) ? false : super.performKeyEquivalent(with: event)
    }

    /// WebKit tells an app about these downloads only in a private way, and the app has no other windows.
    private static let withoutEffect: Set = [
        "WKMenuItemIdentifierDownloadLinkedFile", "WKMenuItemIdentifierDownloadMedia",
        "WKMenuItemIdentifierOpenImageInNewWindow", "WKMenuItemIdentifierOpenMediaInNewWindow",
        "WKMenuItemIdentifierOpenFrameInNewWindow",
    ]

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menu.items.removeAll { Self.withoutEffect.contains($0.identifier?.rawValue ?? "") }
        if let item = menu.items.first(where: { $0.identifier?.rawValue == "WKMenuItemIdentifierDownloadImage" }) {
            item.target = self
            item.action = #selector(saveImage)
        }
    }

    @objc private func saveImage() { onSaveImage() }
}
