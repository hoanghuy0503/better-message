import Foundation
import WebKit

/// Puts the scripts in `Scripts/` into a web view.
@MainActor
enum PageScripts {
    /// The observer and the native bridge live here, out of reach of the page's own scripts.
    static let world = WKContentWorld.world(name: "BetterMessage")

    /// Names and salt shared by the scripts. Random for every launch, so the page cannot rely on
    /// them and message hashes mean nothing outside this run.
    private struct Settings: Encodable {
        var handler = "betterMessage"
        var salt = UUID().uuidString
        var notifyEvent = "n" + UUID().uuidString
        var clickEvent = "c" + UUID().uuidString
    }

    static func install(in controller: WKUserContentController, handler: WKScriptMessageHandler) {
        let settings = Settings()
        controller.add(handler, contentWorld: world, name: settings.handler)
        controller.addUserScript(script(PackageResources.notification_shim_js, settings, in: .page))
        controller.addUserScript(script(PackageResources.chat_list_observer_js, settings, in: world))
    }

    private static func script(_ source: [UInt8], _ settings: Settings, in world: WKContentWorld) -> WKUserScript {
        // Encoding a struct of plain strings cannot fail.
        let settings = String(decoding: try! JSONEncoder().encode(settings), as: UTF8.self)
        let source = """
        (() => {
        'use strict';
        if (location.protocol !== 'https:' || !/(?:^|\\.)facebook\\.com$/.test(location.hostname)) return;
        const SETTINGS = Object.freeze(\(settings));
        \(String(decoding: PackageResources.page_config_js, as: UTF8.self))
        \(String(decoding: source, as: UTF8.self))
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world)
    }
}
