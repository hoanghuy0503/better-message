import BetterMessageCore
import Foundation

/// A message from the injected scripts, checked field by field.
///
/// The page is not trusted. Anything malformed is dropped, text is cleaned and shortened, and chat
/// addresses only survive as a validated `ChatThread`.
enum PageMessage: Equatable {
    /// `isAtTop` is false if the most recent chats may be missing.
    case chatList([ChatRow], isAtTop: Bool)
    case notification(PageNotification)
    /// The news feed is showing.
    case feed
    /// The user clicked a link that leads away from the messages page.
    case link(URL)
    /// The user clicked a link to a file.
    case file(URL)
    /// Facebook says that this app cannot take part in a call. The chat is a guess, by its name.
    case call(ChatThread?)

    private static let maxRows = 200
    private static let maxName = 100
    private static let maxText = 300
    private static let maxAddress = 8192

    init?(body: Any) {
        guard let body = body as? [String: Any] else { return nil }
        switch body["kind"] as? String {
        case "chatList":
            guard let rows = body["rows"] as? [[String: Any]], rows.count <= Self.maxRows,
                  let isAtTop = body["isAtTop"] as? Bool else { return nil }
            self = .chatList(rows.compactMap(Self.row), isAtTop: isAtTop)
        case "notification":
            guard let title = body["title"] as? String else { return nil }
            self = .notification(PageNotification(
                title: PlainText.clean(title, limit: Self.maxName),
                body: PlainText.clean(body["body"] as? String ?? "", limit: Self.maxText),
                thread: (body["path"] as? String).flatMap(ChatThread.init(path:))
            ))
        case "feed":
            self = .feed
        case "call":
            self = .call((body["path"] as? String).flatMap(ChatThread.init(path:)))
        case let kind? where ["link", "file"].contains(kind):
            guard let address = body["url"] as? String, address.utf8.count <= Self.maxAddress,
                  let url = URL(string: address) else { return nil }
            self = kind == "link" ? .link(url) : .file(url)
        default:
            return nil
        }
    }

    private static func row(_ fields: [String: Any]) -> ChatRow? {
        guard let thread = (fields["path"] as? String).flatMap(ChatThread.init(path:)),
              let isUnread = fields["unread"] as? Bool,
              let key = fields["key"] as? String, key.utf8.count <= 32
        else { return nil }
        return ChatRow(
            thread: thread,
            isUnread: isUnread,
            isMuted: fields["muted"] as? Bool ?? false,
            isOwnMessage: fields["own"] as? Bool ?? false,
            textKey: key,
            name: PlainText.clean(fields["name"] as? String ?? "", limit: maxName),
            preview: PlainText.clean(fields["preview"] as? String ?? "", limit: maxText),
            ageInMinutes: (fields["age"] as? Int).flatMap { $0 >= 0 ? $0 : nil }
        )
    }
}
