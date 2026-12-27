import BetterMessageCore
import Foundation
import WebKit

/// Puts the scripts in `Scripts/` into a web view.
@MainActor
struct PageScripts {
    /// Whatever does not have to change the page's own world lives here, out of reach of its scripts.
    static let world = WKContentWorld.world(name: "BetterMessage")

    /// Shared with the scripts. The names and the salt are random for every launch, so the page
    /// cannot rely on them and message hashes mean nothing outside this run.
    private struct Settings: Encodable {
        var handler = "betterMessage"
        var salt = UUID().uuidString
        var notifyEvent = "n" + UUID().uuidString
        var ownerEvent = "o" + UUID().uuidString
        var timesQuestion = "q" + UUID().uuidString
        var timesAnswer = "a" + UUID().uuidString
        var typingEvent = "t" + UUID().uuidString
        var messagePaths = URLPolicy.messagePaths
        var feedPaths = URLPolicy.feedPaths
        var accountPaths = URLPolicy.accountPaths
        var hidesTopBar = true
    }

    private let controller: WKUserContentController
    private var settings = Settings() { didSet { addScripts() } }
    /// Whether Facebook's page is kept from reporting that the user is typing. Takes effect with the next document.
    var hidesTyping = false { didSet { addScripts() } }

    init(controller: WKUserContentController, handler: WKScriptMessageHandler) {
        self.controller = controller
        controller.add(handler, contentWorld: Self.world, name: settings.handler)
        addScripts()
    }

    /// Takes effect with the next document. The one that is showing has to be told separately.
    mutating func setTopBarHidden(_ isHidden: Bool) {
        settings.hidesTopBar = isHidden
    }

    private func addScripts() {
        controller.removeAllUserScripts()
        controller.addUserScript(script(PackageResources.notification_shim_js, in: .page))
        controller.addUserScript(script(PackageResources.keep_worker_alive_js, in: .page))
        controller.addUserScript(script(PackageResources.react_notes_js, in: .page))
        if hidesTyping { controller.addUserScript(script(PackageResources.hide_typing_js, in: .page)) }
        controller.addUserScript(script(PackageResources.messages_only_js, in: Self.world))
        controller.addUserScript(script(PackageResources.chat_list_observer_js, in: Self.world))
        controller.addUserScript(script(PackageResources.message_box_js, in: Self.world))
    }

    private func script(_ source: [UInt8], in world: WKContentWorld) -> WKUserScript {
        // Encoding a struct of plain values cannot fail.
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
