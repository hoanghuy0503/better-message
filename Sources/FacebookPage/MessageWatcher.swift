import BetterMessageCore
import Foundation

/// Watches a page for new messages: which of them deserve a notification, and how many chats are
/// unread.
@MainActor
public final class MessageWatcher {
    private var engine = NotificationEngine()
    private var unread = UnreadCounter() {
        didSet { if unread.count != oldValue.count { onUnreadCount(unread.count) } }
    }
    private let page: ChatPage
    private let isWatching: () -> Bool
    private let onAlert: (MessageAlert) -> Void
    private let onUnreadCount: (Int) -> Void
    private var nextLook: Task<Void, Never>?

    /// - Parameter isWatching: whether the user is looking at the window right now.
    public init(
        page: ChatPage, isWatching: @escaping () -> Bool,
        onAlert: @escaping (MessageAlert) -> Void, onUnreadCount: @escaping (Int) -> Void
    ) {
        self.page = page
        self.isWatching = isWatching
        self.onAlert = onAlert
        self.onUnreadCount = onUnreadCount

        page.onDocumentStart = { [weak self] in
            guard let self else { return }
            nextLook?.cancel()
            engine.pageDidStartLoading()
            unread.pageDidStartLoading(isMessagesPage: self.page.isOnMessages)
        }
        page.onChatList = { [weak self] rows, isAtTop in
            guard let self else { return }
            unread.receive(rows, isAtTop: isAtTop, now: .now)
            look(at: rows)
        }
        page.onPageNotification = { [weak self] notification in self?.receive(notification) }
    }

    private var attention: Attention { Attention(openThread: page.openThread, isWatching: isWatching()) }

    private func look(at rows: [ChatRow]) {
        nextLook?.cancel()
        engine.receive(rows, attention: attention, now: .now).forEach(onAlert)
        guard let date = engine.nextLookAt else { return }
        nextLook = Task { [weak self] in
            // Slightly later, because timers and dates use different clocks.
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow + 0.1))
            if !Task.isCancelled { self?.look(at: rows) }
        }
    }

    private func receive(_ notification: PageNotification) {
        engine.receive(notification, now: .now)
        // Slightly later here too.
        DispatchQueue.main.asyncAfter(deadline: .now() + NotificationEngine.holdTime + 0.1) { [weak self] in
            guard let self else { return }
            engine.releaseHeldNotifications(attention: attention, now: .now).forEach(onAlert)
        }
    }
}
