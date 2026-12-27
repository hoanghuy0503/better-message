import AppKit
import WebKit

/// A web view whose context menu only offers what works in this app.
final class PageView: WKWebView {
    var onSaveImage: () -> Void = {}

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
