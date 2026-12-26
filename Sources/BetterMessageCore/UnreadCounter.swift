import Foundation

/// Counts the most recent chats that have unread messages, for the Dock badge.
///
/// Facebook's page only holds the rows near the visible part of the chat list, so a full count is
/// not possible. The number in the page's title is no alternative: it counts Facebook's
/// notifications.
public struct UnreadCounter: Sendable {
    /// About as many rows as the page holds in a small window while the list is at its top. More
    /// would make the number depend on the size of the window.
    static let countedRows = 20
    /// Facebook fills the list in stages, after a page load and after scrolling. An unread chat that
    /// is missing may still come, so it counts for this long.
    static let patience: TimeInterval = 60

    public var count: Int { unread.count }
    private var unread: Set<ChatThread> = []
    /// Unread chats that are not among the counted rows, and since when.
    private var missing: [ChatThread: Date] = [:]

    public init() {}

    /// Call when a new document starts loading.
    public mutating func pageDidStartLoading(isMessagesPage: Bool) {
        missing = [:]
        // After a reload the same chats will return. Anywhere else, such as after logging out, the
        // old number means nothing.
        if !isMessagesPage { unread = [] }
    }

    /// - Parameter isAtTop: whether `rows` starts with the most recent chat.
    public mutating func receive(_ rows: [ChatRow], isAtTop: Bool, now: Date) {
        unread.subtract(rows.filter { !Self.counts($0) }.map(\.thread))
        guard isAtTop else {
            // Further down, the most recent chats are not on the page. What is known about them stays.
            missing = [:]
            return
        }
        let counted = rows.prefix(Self.countedRows)
        unread.formUnion(counted.filter(Self.counts).map(\.thread))

        let absent = unread.subtracting(counted.map(\.thread))
        missing = Dictionary(uniqueKeysWithValues: absent.map { ($0, missing[$0] ?? now) })
        unread.subtract(absent.filter { now.timeIntervalSince(missing[$0]!) >= Self.patience })
    }

    private static func counts(_ row: ChatRow) -> Bool { row.isUnread && !row.isMuted }
}
