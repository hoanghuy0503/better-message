/// A message the user has submitted, and the only chat it may go to.
public struct OutgoingMessage: Equatable, Sendable {
    public let text: String
    public let thread: ChatThread
}

/// What the user has written in the private composer: one draft for each chat, and the submitted messages that
/// Facebook has not taken yet.
///
/// All of it exists only in memory. It is never written to disk or to a log.
public struct Drafts: Sendable {
    /// The chat whose draft is showing.
    public private(set) var thread: ChatThread?
    private var texts: [Chat: String] = [:]
    private var outbox: [OutgoingMessage] = []

    /// An encrypted and a normal chat with the same person are two chats. One that moves to another folder, such as an
    /// accepted message request, is still the same.
    private struct Chat: Hashable {
        let id: String
        let isEncrypted: Bool

        init(_ thread: ChatThread) { (id, isEncrypted) = (thread.id, thread.isEncrypted) }
    }

    public init() {}

    public mutating func open(_ thread: ChatThread?) { self.thread = thread }

    /// The draft of the open chat. Without a chat there is none.
    public var text: String {
        get { thread.flatMap { texts[Chat($0)] } ?? "" }
        set {
            guard let thread else { return }
            texts[Chat(thread)] = newValue.isEmpty ? nil : newValue
        }
    }

    /// Turns the draft of the open chat into a message, without the space around it. An empty draft stays a draft.
    public mutating func submit() {
        // Every kind of line break becomes a plain one.
        let lines = String(text.map { $0.isNewline ? "\n" : $0 })
        let start = lines.drop { $0.isWhitespace }
        guard let thread, let end = start.lastIndex(where: { !$0.isWhitespace }) else { return }
        outbox.append(OutgoingMessage(text: String(start[...end]), thread: thread))
        text = ""
    }

    /// Messages are sent one at a time, in the order they were written.
    public var nextMessage: OutgoingMessage? { outbox.first }

    /// Call once for every message, with the result of sending it.
    ///
    /// If it was not sent, all waiting messages become drafts again, in front of what has been written since. The
    /// user has to see the problem before anything else is sent.
    public mutating func finish(_ message: OutgoingMessage, isSent: Bool) {
        guard outbox.first == message else { return }
        if isSent {
            outbox.removeFirst()
            return
        }
        for message in outbox.reversed() {
            let chat = Chat(message.thread)
            texts[chat] = [message.text, texts[chat]].compactMap(\.self).joined(separator: "\n")
        }
        outbox = []
    }

    /// Someone else may log in next.
    public mutating func removeAll() {
        texts = [:]
        outbox = []
    }
}
