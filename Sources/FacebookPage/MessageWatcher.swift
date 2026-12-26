import BetterMessageCore
import Foundation

/// Connects a page to the `NotificationEngine` and reports the messages worth a notification.
@MainActor
public final class MessageWatcher {
    private var engine = NotificationEngine()
    private let page: ChatPage
    private let isWatching: () -> Bool
    private let onAlert: (MessageAlert) -> Void

    /// - Parameter isWatching: whether the user is looking at the window right now.
    public init(page: ChatPage, isWatching: @escaping () -> Bool, onAlert: @escaping (MessageAlert) -> Void) {
        self.page = page
        self.isWatching = isWatching
        self.onAlert = onAlert

        page.onDocumentStart = { [weak self] in self?.engine.pageDidStartLoading() }
        page.onChatList = { [weak self] rows, _ in
            guard let self else { return }
            engine.receive(rows, attention: attention, now: .now).forEach(self.onAlert)
        }
        page.onPageNotification = { [weak self] notification in self?.receive(notification) }
    }

    private var attention: Attention { Attention(openThread: page.openThread, isWatching: isWatching()) }

    private func receive(_ notification: PageNotification) {
        engine.receive(notification, now: .now)
        // Slightly longer than the hold itself, because timers and dates use different clocks.
        DispatchQueue.main.asyncAfter(deadline: .now() + NotificationEngine.holdTime + 0.1) { [weak self] in
            guard let self else { return }
            engine.releaseHeldNotifications(attention: attention, now: .now).forEach(onAlert)
        }
    }
}
