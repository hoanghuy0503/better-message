import AppKit
import BetterMessageCore
import WebKit

public enum SendProblem: String, Sendable {
    /// Another chat opened.
    case chatChanged
    /// There is no message box, or it is not certain that it belongs to this chat.
    case noMessageBox
    /// There is something else in Facebook's message box.
    case occupied
    /// Facebook's message box did not take the text.
    case refused
    /// The page went away right after Enter. The message may have been sent or not.
    case unknown
}

/// Sends messages the way a person would: it puts the text into Facebook's message box and presses Enter once.
///
/// Every check is in message-box.js, because only there does nothing change between a check and what follows.
@MainActor
final class MessageBox {
    /// Facebook ignores a second Enter within a quarter of a second.
    private static let pause: Duration = .milliseconds(300)
    private var lastEnter: ContinuousClock.Instant?
    /// The last key press made here.
    private(set) var enter: NSEvent?
    private unowned let webView: WKWebView

    init(webView: WKWebView) { self.webView = webView }

    func send(_ message: OutgoingMessage) async -> SendProblem? {
        if let lastEnter { try? await Task.sleep(until: lastEnter + Self.pause, clock: .continuous) }
        let text: [String: Any] = ["text": message.text, "path": message.thread.path]
        let state = await ask("prepareMessage(text, path)", text)
        guard state == "ready" else { return state.flatMap(SendProblem.init) ?? .refused }

        lastEnter = .now
        pressEnter()
        let result = await ask("finishMessage()")
        return result == "sent" ? nil : result.flatMap(SendProblem.init) ?? .unknown
    }

    /// Moves the page's focus into the message box.
    func prepareToPaste(into thread: ChatThread) async -> SendProblem? {
        let state = await ask("prepareToPaste(path)", ["path": thread.path])
        return state == "ready" ? nil : state.flatMap(SendProblem.init) ?? .refused
    }

    /// Returns nil if the page is gone, or was replaced in the meantime.
    private func ask(_ question: String, _ arguments: [String: Any] = [:]) async -> String? {
        try? await webView.callAsyncJavaScript(
            "return await window.betterMessage.\(question)", arguments: arguments, in: nil, contentWorld: PageScripts.world
        ) as? String
    }

    /// Works without the keyboard focus, so the user can go on writing.
    private func pressEnter() {
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: webView.window?.windowNumber ?? 0, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
            )!
        }
        let enter = event(.keyDown)
        self.enter = enter
        webView.keyDown(with: enter)
        webView.keyUp(with: event(.keyUp))
    }
}
