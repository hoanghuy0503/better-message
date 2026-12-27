import Foundation

/// One line of the chat list, reduced to what notifications need.
public struct ChatRow: Equatable, Sendable {
    public var thread: ChatThread
    public var isUnread: Bool
    public var isMuted: Bool
    /// The last message was sent by the user.
    public var isOwnMessage: Bool
    /// Changes when the last message changes. A salted hash: it cannot be turned back into text.
    public var textKey: String
    /// Sender or group name and last message. Empty for chats already read: their text never
    /// leaves the page.
    public var name: String
    public var preview: String
    /// Age of the last message, if the page's time label could be understood.
    public var ageInMinutes: Int?
    /// When the last message was sent, if the page tells. Unlike the label, this is exact.
    public var sentAt: Date?

    public init(
        thread: ChatThread, isUnread: Bool, isMuted: Bool = false, isOwnMessage: Bool = false,
        textKey: String, name: String = "", preview: String = "", ageInMinutes: Int? = nil, sentAt: Date? = nil
    ) {
        self.thread = thread
        self.isUnread = isUnread
        self.isMuted = isMuted
        self.isOwnMessage = isOwnMessage
        self.textKey = textKey
        self.name = name
        self.preview = preview
        self.ageInMinutes = ageInMinutes
        self.sentAt = sentAt
    }
}

/// A call the page made to `new Notification(…)`.
public struct PageNotification: Equatable, Sendable {
    public var title: String
    public var body: String
    public var thread: ChatThread?

    public init(title: String, body: String, thread: ChatThread? = nil) {
        self.title = title
        self.body = body
        self.thread = thread
    }
}

/// A notification to show to the user.
public struct MessageAlert: Equatable, Sendable {
    public var sender: String
    public var text: String
    /// Nil if the page did not say which chat it is.
    public var thread: ChatThread?

    public init(sender: String, text: String, thread: ChatThread?) {
        self.sender = sender
        self.text = text
        self.thread = thread
    }
}

/// What the user has in front of them.
public struct Attention: Equatable, Sendable {
    public var openThread: ChatThread?
    /// The window is on screen and in use, so the open chat is being read right now.
    public var isWatching: Bool

    public init(openThread: ChatThread? = nil, isWatching: Bool = false) {
        self.openThread = openThread
        self.isWatching = isWatching
    }
}

/// Decides which chat list changes and page notifications are new messages worth showing.
///
/// Two sources can report the same message: the chat list, and the page calling
/// `new Notification(…)`. The list knows the chat, whether it is muted and whether it is open, so
/// it wins. A page notification waits `holdTime` for the list to report the same message and is
/// shown only if that does not happen.
///
/// Everything here lives in memory and is gone when the app quits.
public struct NotificationEngine: Sendable {
    /// After a page load, chats appear in stages and previews fill in late. During this time only
    /// a known chat that got new text *and* moved up counts as a new message.
    static let settlingTime: TimeInterval = 10
    /// For some time after that, old messages can still get new words, above all in encrypted chats.
    static let rewordingTime: TimeInterval = 120
    /// How long a page notification waits for the chat list to report the same message.
    public static let holdTime: TimeInterval = 1.5
    /// How long a report from the list can cancel the page's notification for the same message.
    static let pairingTime: TimeInterval = 30
    /// How long the list may take to report a message that was already shown for the page. While the
    /// list is scrolled down, the newest chats are not on the page. Covers all that looks recent.
    static let lateReportTime: TimeInterval = 240
    /// New text and its bold style can arrive in separate updates this far apart.
    static let splitUpdateTime: TimeInterval = 10
    /// The same text sent again changes nothing but the exact time. In encrypted chats, the time of a new message can
    /// also arrive before its text. So the old text has to stay this long before it counts as sent again.
    static let repeatTime: TimeInterval = 3
    /// The same for a message that was sent longer ago than this. After sleep, many arrive at once.
    static let lateRepeatTime: TimeInterval = 15
    /// A smaller step in time is a correction, not another message.
    static let smallestRepeatGap: TimeInterval = 1
    private static let maxJudgedKeys = 20

    private struct Chat {
        var isUnread = false
        var textKey = ""
        var ageInMinutes: Int?
        /// Set while a text change still waits to be judged.
        var changedAt: Date?
        /// Texts already judged since the chat was last read.
        var judgedKeys: [String] = []
        /// When the last message was sent.
        var sentAt: Date?
        /// When each message that repeats the same text starts to count.
        var repeatsDueAt: [Date] = []
        /// Set when a message was judged while the page still had the time of the one before.
        var judgedEarlyAt: Date?
    }

    private struct ListReport {
        var row: ChatRow
        var at: Date
    }

    private struct TimedNotification {
        var notification: PageNotification
        var at: Date
    }

    private var chats: [ChatThread: Chat] = [:]
    private var order: [ChatThread] = []
    private var lastLookAt: Date?
    private var settledAt: Date?
    /// When `receive` needs the same rows again, because the page reports nothing while its list stays the same.
    public private(set) var nextLookAt: Date?

    private var listReports: [ListReport] = []
    private var held: [TimedNotification] = []
    private var shownFromPage: [TimedNotification] = []

    public init() {}

    /// Call when a new document starts loading (launch, reload, recovery after a crash).
    public mutating func pageDidStartLoading() {
        settledAt = nil
        held = []
    }

    /// Takes the current chat list and returns the messages that are new.
    public mutating func receive(
        _ rows: [ChatRow], attention: Attention, now: Date
    ) -> [MessageAlert] {
        nextLookAt = nil
        guard !rows.isEmpty else { return [] }
        forgetOldReports(now: now)

        // Whatever is unread at launch is old, however recent it looks.
        let isFirstLook = lastLookAt == nil
        let settledAt = self.settledAt ?? now + Self.settlingTime
        self.settledAt = settledAt
        let isSettling = now < settledAt
        // After sleep, a message labelled "2h" can still be newer than our last look.
        let recentLimit = 2 + Int(now.timeIntervalSince(lastLookAt ?? now) / 60)
        let overtakers = Self.overtakers(in: rows, previousOrder: order)
        let wasListed = Set(order)

        var alerts: [MessageAlert] = []
        // The newest chat stands on top. Messages found in the same look, such as after sleep, are
        // announced from the bottom up, in the order they arrived.
        for row in rows.reversed() {
            let isOpen = row.thread == attention.openThread
            let isWatched = isOpen && attention.isWatching

            var chat = chats[row.thread] ?? Chat(textKey: row.textKey)
            let textChanged = chat.textKey != row.textKey
            if textChanged {
                // Facebook removes rows far outside the visible part of the list. One that returns
                // may have changed long ago, so it has to look recent, like a chat never seen before.
                let isReturning = !isSettling && !wasListed.contains(row.thread)
                chat.changedAt = isReturning ? nil : now
            }
            let hasNewText = chat.changedAt.map { now.timeIntervalSince($0) < Self.splitUpdateTime } ?? false
            let overtook = overtakers.contains(row.thread)
            // Without new text (a chat seen for the first time, or the same words again) a row has to look recent.
            // Scrolling and list filters also reveal old unread chats.
            let looksRecent = row.ageInMinutes.map { $0 <= recentLimit } ?? overtook

            // The exact time tells whether the same words were sent again.
            let gap = chat.sentAt.flatMap { row.sentAt?.timeIntervalSince($0) } ?? 0
            let isLater = textChanged ? gap > 0 : gap >= Self.smallestRepeatGap
            // It may have arrived in an earlier look, and seemed to belong to a repeat of the last text.
            let hasNewTime = isLater || !chat.repeatsDueAt.isEmpty
            let hasOldTime = chat.sentAt != nil && row.sentAt != nil && !hasNewTime
            if isLater || chat.sentAt == nil || (textChanged && row.sentAt == nil) { chat.sentAt = row.sentAt }
            if textChanged {
                if hasNewTime { chat.judgedKeys.removeAll { $0 == row.textKey } }
                chat.repeatsDueAt = []
            } else if isLater, let sentAt = row.sentAt {
                let wasExpected = chat.judgedEarlyAt.map { now.timeIntervalSince($0) < Self.splitUpdateTime } ?? false
                chat.judgedEarlyAt = nil
                // For some time after a page load, and in a row that returns, the last message can be old.
                let isCredible = !isSettling
                    && (looksRecent || (wasListed.contains(row.thread) && now >= settledAt + Self.rewordingTime))
                if isCredible, !wasExpected {
                    let isLate = now.timeIntervalSince(sentAt) > Self.lateRepeatTime
                    chat.repeatsDueAt.append(now + (isLate ? Self.lateRepeatTime : Self.repeatTime))
                }
            }

            // An old message with new words looks as old as before. One that arrives late, such as after a lost
            // connection, is younger than the last one or moves its chat up.
            let isReworded = hasNewText && !overtook && now < settledAt + Self.rewordingTime
                && row.ageInMinutes.map { $0 > recentLimit && $0 >= chat.ageInMinutes ?? 0 } ?? false

            // The page may treat the open chat as read even though nobody is looking at it.
            // An empty name means the page believes it is being looked at.
            let isUnwatchedNews = isOpen && !isWatched && (hasNewText || !chat.repeatsDueAt.isEmpty)
                && !row.isOwnMessage && !row.name.isEmpty
            let countsAsUnread = row.isUnread || isUnwatchedNews

            // Once a chat has been read or answered, the same words count as a new message again.
            if (chat.isUnread && !row.isUnread) || (textChanged && !countsAsUnread) {
                chat.judgedKeys = []
            }
            chat.isUnread = row.isUnread
            chat.textKey = row.textKey
            chat.ageInMinutes = row.ageInMinutes

            var newMessages = 0
            if !countsAsUnread || isWatched { chat.repeatsDueAt = [] }
            if !chat.repeatsDueAt.isEmpty {
                newMessages = chat.repeatsDueAt.count { $0 <= now }
                chat.repeatsDueAt.removeAll { $0 <= now }
            } else if countsAsUnread, !isFirstLook, !chat.judgedKeys.contains(row.textKey),
                      isSettling ? hasNewText && overtook : (hasNewText && !isReworded) || looksRecent {
                newMessages = 1
                chat.judgedEarlyAt = hasOldTime ? now : nil
            }

            if isWatched {
                chat.judgedKeys = [row.textKey]
                chat.changedAt = nil
            } else if countsAsUnread, !isReworded {
                // A reworded message stays open for a moment, in case only its label is late.
                chat.judgedKeys.removeAll { $0 == row.textKey }
                chat.judgedKeys = (chat.judgedKeys + [row.textKey]).suffix(Self.maxJudgedKeys)
                chat.changedAt = nil
            }
            chats[row.thread] = chat

            guard !row.isOwnMessage else { continue }
            for _ in 0..<newMessages where !claimPageTwin(of: row, now: now) && !row.isMuted && !isWatched {
                alerts.append(MessageAlert(sender: row.name, text: row.preview, thread: row.thread))
            }
        }

        order = rows.map(\.thread)
        lastLookAt = now
        nextLookAt = order.compactMap { chats[$0]?.repeatsDueAt.min() }.min()
        return alerts
    }

    /// Takes a notification from the page. Call `releaseHeldNotifications` after `holdTime`.
    public mutating func receive(_ notification: PageNotification, now: Date) {
        forgetOldReports(now: now)
        if let twin = listReports.firstIndex(where: { Self.isSameMessage($0.row, notification) }) {
            listReports.remove(at: twin)
        } else {
            held.append(TimedNotification(notification: notification, at: now))
        }
    }

    /// Returns the page notifications that the chat list did not report in time.
    public mutating func releaseHeldNotifications(attention: Attention, now: Date) -> [MessageAlert] {
        let due = held.filter { now.timeIntervalSince($0.at) >= Self.holdTime }
        held.removeAll { now.timeIntervalSince($0.at) >= Self.holdTime }

        return due.compactMap { entry in
            let notification = entry.notification
            if let thread = notification.thread, attention.isWatching, thread == attention.openThread {
                return nil
            }
            shownFromPage.append(TimedNotification(notification: notification, at: now))
            return MessageAlert(sender: notification.title, text: notification.body, thread: notification.thread)
        }
    }

    // MARK: - Pairing the two sources

    /// Matches a new list message with the page's notification for it.
    /// Returns true if the user has already been shown this message.
    private mutating func claimPageTwin(of row: ChatRow, now: Date) -> Bool {
        if let twin = held.firstIndex(where: { Self.isSameMessage(row, $0.notification) }) {
            held.remove(at: twin)
            return false
        }
        if let twin = shownFromPage.firstIndex(where: { Self.isSameMessage(row, $0.notification) }) {
            shownFromPage.remove(at: twin)
            return true
        }
        listReports.append(ListReport(row: row, at: now))
        return false
    }

    private mutating func forgetOldReports(now: Date) {
        listReports.removeAll { now.timeIntervalSince($0.at) > Self.pairingTime }
        shownFromPage.removeAll { now.timeIntervalSince($0.at) > Self.lateReportTime }
    }

    static func isSameMessage(_ row: ChatRow, _ notification: PageNotification) -> Bool {
        if let thread = notification.thread { return thread == row.thread }
        let words = words(in: notification.title + " " + notification.body)
        let name = Self.words(in: row.name), preview = Self.words(in: row.preview)
        return (name != " " && words.contains(name)) || (preview != " " && words.contains(preview))
    }

    /// Words separated and surrounded by single spaces, so that "An" does not match "Anna".
    private static func words(in text: String) -> String {
        let words = text.split { !($0.isLetter || $0.isNumber) }
        return words.isEmpty ? " " : " " + words.joined(separator: " ") + " "
    }

    // MARK: - List order

    /// Chats that now stand above a chat they used to stand below, or that were not listed before.
    ///
    /// A new message moves its chat up. Pinned chats stay on top, so "is first" would not work.
    static func overtakers(in rows: [ChatRow], previousOrder: [ChatThread]) -> Set<ChatThread> {
        let previousIndex = Dictionary(
            zip(previousOrder, previousOrder.indices), uniquingKeysWith: { first, _ in first }
        )
        var result: Set<ChatThread> = []
        var lowestBelow = Int.max
        for row in rows.reversed() {
            let index = previousIndex[row.thread]
            if lowestBelow < index ?? Int.max { result.insert(row.thread) }
            if let index { lowestBelow = min(lowestBelow, index) }
        }
        return result
    }
}
